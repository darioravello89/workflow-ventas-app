import SwiftUI
import AppKit
import UserNotifications
import WorkflowCore

@MainActor final class AppModel: ObservableObject {
    @Published var data = Workspace()
    @Published var error: String?
    @Published var selectedID: String? = nil
    @Published var section = "Por revisar"
    @Published var search = ""
    @Published var showDemo = false
    @Published var notifications = UserDefaults.standard.bool(forKey: "followUpNotifications")
    @Published var connectionStatus = "Ingresá a XPortal para conectar Ventas"
    @Published var lastVerified: Date?
    @Published var mobileStatus = "Sin conectar"
    @Published var connecting = false
    @Published var showConnection = false
    @Published var remoteBusy = false
    let api: SalesAPI
    private var syncTask: Task<Void,Never>?
    private var syncing = false
    let storage: FileStorage?
    let engine: WorkflowEngine?
    init() {
        let saved = try? KeychainVault.read(service: "sales-session")
        let tokens = saved.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(SalesTokens.self, from: $0) }
        api = SalesAPI(tokens: tokens)
        do {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Workflow Ventas")
            let store = try FileStorage(directory: directory)
            let core = try WorkflowEngine(storage: store, seed: true)
            storage = store; engine = core; data = core.workspace; selectedID = data.prospects.first?.id
        } catch { storage = nil; engine = nil; self.error = error.localizedDescription }
        api.onTokens = { tokens in
            if let tokens { let bytes=try JSONEncoder().encode(tokens);try KeychainVault.save(String(decoding:bytes,as:UTF8.self), service:"sales-session") }
            else {try KeychainVault.remove(service:"sales-session")}
        }
        syncTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(nanoseconds:30_000_000_000)
            }
        }
    }
    func connect(username:String,password:String) async {
        connecting=true;defer{connecting=false}
        do {try await api.login(username:username,password:password);showConnection=false;await sync()}
        catch {self.error=error.localizedDescription;connectionStatus="No conectado"}
    }
    func disconnect() async {
        do {try await api.logout();connectionStatus="Sesión cerrada";mobileStatus="Sin conectar"}
        catch {self.error=error.localizedDescription}
    }
    func sync() async {
        guard !syncing,let engine else{return}
        syncing=true;defer{syncing=false}
        // Browser bridge is independent of network login.
        ingestBrowserInbox()
        guard api.signedIn else {connectionStatus="Conectá XPortal para activar la lectura";return}
        do {
            var page=1
            var unverified=0
            repeat {
                let result=try await api.conversations(page:page)
                for input in result.items {try engine.synchronize(input)}
                data=engine.workspace;lastVerified=result.observedAt;unverified += result.unverifiedCount ?? 0
                if selected?.demo != false,let p=data.prospects.first(where:{!$0.demo}) {selectedID=p.id}
                if !result.hasMore {break}
                page+=1
            } while page<=10
            connectionStatus=page>10 ? "Lectura parcial: más de 500 conversaciones" : unverified>0 ? "Lectura conectada · \(unverified) conversaciones requieren verificar identidad" : "Lectura automática conectada"
            for remote in data.remoteReviews ?? [] where ["publishing","pending"].contains(remote.state) {
                if !engine.remoteIsCurrent(remote) {
                    try await api.invalidate(remote);try engine.markRemoteInvalidated(remote.id)
                } else {
                    do {let receipt=try await api.receipt(remote);try engine.recordRemoteReceipt(remote.id,receipt:receipt)}
                    catch let problem as APIProblem where problem.status==404 {mobileStatus="Publicación por conciliar: no hay recibo"}
                    catch let problem as APIProblem where problem.status==409 {try engine.markRemoteInvalidated(remote.id)}
                }
            }
            data=engine.workspace
            mobileStatus=(data.remoteReviews ?? []).contains(where:{$0.state=="pending"}) ? "Hay revisiones pendientes en el celular" : "Bandeja actualizada"
        } catch {connectionStatus=error.localizedDescription}
    }
    func publishCurrentReview() async {
        guard !remoteBusy,let engine,let draft=currentDraft else{return}
        guard api.signedIn else{showConnection=true;return}
        remoteBusy=true;defer{remoteBusy=false}
        do {
            await sync()
            let remote=try engine.prepareRemoteReview(draft.id)
            data=engine.workspace
            // If a prior attempt timed out, read the same id/revision before publishing again.
            let receipt:RemoteReceipt
            do {receipt=try await api.receipt(remote)}
            catch let problem as APIProblem where problem.status==404 {receipt=try await api.publish(remote,objective:draft.objective)}
            try engine.recordRemoteReceipt(remote.id,receipt:receipt);data=engine.workspace
            mobileStatus="Propuesta publicada en XPortal Mobile"
        } catch {self.error=error.localizedDescription;mobileStatus="No se pudo confirmar la publicación"}
    }
    func ingestBrowserInbox() {
        guard let storage,let engine else{return}
        let folder=storage.directory.appendingPathComponent("browser-inbox")
        guard let urls=try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) else{return}
        for url in urls.filter({$0.pathExtension=="json"}).prefix(100) {
            do {
                let bytes=try Data(contentsOf:url)
                guard bytes.count<1_000_000 else{continue}
                let input=try SalesAPI.decoder().decode(InputConversation.self,from:bytes)
                guard input.channel == .whatsapp,input.account=="Ventas" else{continue}
                try engine.synchronize(input)
            } catch {continue}
        }
        data=engine.workspace
    }
    func run(_ action: (WorkflowEngine) throws -> Void) {
        guard let engine else { return }
        do { try action(engine); data = engine.workspace; refreshNotifications() } catch { self.error = error.localizedDescription }
    }
    var selected: Prospect? { data.prospects.first { $0.id == selectedID && (!$0.demo || showDemo) } }
    var currentDraft: Draft? { data.drafts.last { $0.prospectID == selectedID } }
    var currentOperation: SendOperation? { data.operations.last { $0.review.prospectID == selectedID } }
    var prospects: [Prospect] {
        data.prospects.filter { p in
            let d = data.drafts.last { $0.prospectID == p.id }
            let matches = search.isEmpty || "\(p.name) \(p.phone) \(p.id) \(p.business)".localizedCaseInsensitiveContains(search)
            let include: Bool
            switch section {
            case "Por revisar": include = d?.state == .draft || d?.state == .awaitingManual || d?.state == .uncertain
            case "Sin responder": include = p.messages.last?.incoming == true && !p.doNotContact
            case "Seguimientos": include = !p.doNotContact && p.taskState == "Pendiente" && p.nextFollowUp.map { $0 < Cordoba.calendar.startOfDay(for: Date()).addingTimeInterval(86400) } == true
            default: include = true
            }
            return include && matches && (!p.demo || showDemo)
        }
    }
    func openOriginal(_ p: Prospect) {
        do {
            guard !p.demo else { throw WorkflowError.blocked("Es una ficha de demostración: no se abre una conversación real.") }
            if p.channel == .whatsapp { try ChromeSalesAdapter.conversation(phone: p.phone) } else { try XPortalAdapter.open() }
        } catch { self.error = error.localizedDescription }
    }
    func attach(_ draft: Draft) {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let storage {
            do { let file = try storage.importAttachment(url); run { try $0.edit(draft.id, attachments: draft.attachments + [file]) } }
            catch { self.error = error.localizedDescription }
        }
    }
    func notificationSetting(_ enabled: Bool) {
        guard enabled else { notifications = false; UserDefaults.standard.set(false, forKey: "followUpNotifications"); UNUserNotificationCenter.current().removeAllPendingNotificationRequests(); return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { allowed, _ in
            Task { @MainActor in self.notifications = allowed; UserDefaults.standard.set(allowed, forKey: "followUpNotifications"); self.refreshNotifications() }
        }
    }
    func refreshNotifications() {
        guard notifications else { return }
        let center = UNUserNotificationCenter.current(); center.removeAllPendingNotificationRequests()
        for p in data.prospects where !p.doNotContact && p.taskState == "Pendiente" {
            guard let date = p.nextFollowUp, date > Date() else { continue }
            let content = UNMutableNotificationContent(); content.title = "Workflow Ventas"; content.body = "Tenés un seguimiento para revisar. Abrí la bandeja."; content.sound = .default
            var dc = Cordoba.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date); dc.timeZone = Cordoba.calendar.timeZone
            center.add(UNNotificationRequest(identifier: "followup-\(p.id)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: false)))
        }
    }
}

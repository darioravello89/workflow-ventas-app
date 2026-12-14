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
    @Published var databaseStatus = "BD sin conectar"
    @Published var databaseConfigured = false
    @Published var databaseBusy = false
    @Published var databaseSaved = false
    @Published var databaseTagsAvailable = false
    @Published var sendingBusy = false
    @Published var sendStatus = ""
    private var lastAutomaticOpen: [String: Date] = [:]
    @Published var sessionPersistenceNote = ""
    private var databaseRestoreAllowed = true
    private(set) var databaseCredentials: DatabaseCredentials?
    let database = DirectSalesDatabase()
    let api: SalesAPI
    private var syncTask: Task<Void,Never>?
    private var syncing = false
    let storage: FileStorage?
    let engine: WorkflowEngine?
    init() {
        api = SalesAPI()
        do {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Workflow Ventas")
            let store = try FileStorage(directory: directory)
            let core = try WorkflowEngine(storage: store, seed: true)
            storage = store; engine = core; data = core.workspace; selectedID = data.prospects.first?.id
        } catch { storage = nil; engine = nil; self.error = error.localizedDescription }
        api.onTokens = { [weak self] tokens in
            do {
                if let tokens { let bytes=try JSONEncoder().encode(tokens);try KeychainVault.save(String(decoding:bytes,as:UTF8.self), service:"sales-session") }
                else { try KeychainVault.remove(service:"sales-session") }
                UserDefaults.standard.set(tokens == nil, forKey: "salesSessionRestoreDisabled")
                self?.sessionPersistenceNote = ""
            } catch { UserDefaults.standard.set(true, forKey: "salesSessionRestoreDisabled"); self?.sessionPersistenceNote = tokens == nil ? "Sesión cerrada. No se pudo eliminar la copia del Llavero; su recuperación automática quedó desactivada." : "Sesión activa solo mientras la app esté abierta. El Llavero no permitió guardar el cambio." }
        }
        // Never block SwiftUI startup or ask for the Mac password automatically.
        Task { [weak self] in
            let restored = await Task.detached { () -> (SalesTokens?, DatabaseCredentials?) in
                let session = (try? KeychainVault.read(service: "sales-session")).flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(SalesTokens.self, from: $0) }
                let database = (try? KeychainVault.read(service: "sales-database")).flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(DatabaseCredentials.self, from: $0) }
                return (session, database)
            }.value
            if !UserDefaults.standard.bool(forKey: "salesSessionRestoreDisabled"), let tokens = restored.0 { self?.api.restoreSession(tokens) }
            if self?.databaseRestoreAllowed == true, !UserDefaults.standard.bool(forKey: "salesDatabaseRestoreDisabled"), let credentials = restored.1 {
                self?.databaseCredentials = credentials; self?.databaseConfigured = true; self?.databaseSaved = true
            }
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
        if databaseConfigured { await syncDatabase() }
        await resumeApprovedSends()
        guard api.signedIn else {connectionStatus=databaseConfigured ? databaseStatus : "WhatsApp local activo · XPortal sin conectar";return}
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
            await resumeApprovedSends()
        } catch {connectionStatus=databaseConfigured ? databaseStatus + " · aprobación móvil pendiente" : error.localizedDescription}
    }
    func connectDatabase(_ credentials: DatabaseCredentials) async throws {
        guard !databaseBusy else { throw WorkflowError.blocked("La BD está ocupada. Esperá a que termine la operación actual.") }
        databaseBusy = true; defer { databaseBusy = false }
        databaseRestoreAllowed = false
        try await database.test(credentials)
        _ = try await database.businesses(credentials)
        let page = try await database.prospectSnapshot(credentials)
        let rows = page.items; databaseTagsAvailable = page.tagsAvailable
        do {
            try KeychainVault.save(String(decoding: JSONEncoder().encode(credentials), as: UTF8.self), service: "sales-database")
            databaseSaved = true
        } catch { databaseSaved = false }
        UserDefaults.standard.set(!databaseSaved, forKey: "salesDatabaseRestoreDisabled")
        databaseCredentials = credentials; databaseConfigured = true
        try engine?.importDatabaseProspects(rows); data = engine?.workspace ?? data
        databaseStatus = "BD conectada · \(rows.count) fichas recientes de vendedor"
        if !page.tagsAvailable { databaseStatus += " · etiquetas pendientes de habilitar" }
        connectionStatus = databaseStatus
    }
    func disconnectDatabase() throws {
        guard !databaseBusy else { throw WorkflowError.blocked("Esperá a que termine la operación de BD.") }
        databaseRestoreAllowed = false
        UserDefaults.standard.set(true, forKey: "salesDatabaseRestoreDisabled")
        databaseCredentials = nil; databaseConfigured = false; databaseSaved = false; databaseStatus = "BD sin conectar"
        try KeychainVault.remove(service: "sales-database")
    }
    func syncDatabase() async {
        guard !databaseBusy, let credentials = databaseCredentials, let engine else { return }
        databaseBusy = true; defer { databaseBusy = false }
        do {
            let page = try await database.prospectSnapshot(credentials)
            let rows = page.items; databaseTagsAvailable = page.tagsAvailable
            for p in engine.workspace.prospects.filter({ !$0.demo && $0.verified && $0.sourceID != nil && $0.databaseProspectID == nil }).prefix(10) {
                if let existing = try await database.uniqueExistingProspect(phone: p.phone, credentials: credentials) {
                    try engine.linkDatabase(p.id, databaseID: existing.id, expectedPhone: p.phone, name: existing.name, business: existing.business)
                }
            }
            try engine.importDatabaseProspects(rows)
            try engine.classifyObservedConversations()
            try engine.refreshUntouchedSuggestions()
            // Persisted event IDs reconcile uncertain responses before another insert.
            for p in engine.workspace.prospects.filter({ page.tagsAvailable && !$0.demo && $0.databaseProspectID != nil && $0.salesStageEventID != nil && $0.salesStageEventID != $0.databaseStageEventID }).prefix(10) {
                guard let id = p.databaseProspectID, let event = p.salesStageEventID, let stage = p.salesStage else { continue }
                try await database.recordStage(databaseID: id, expectedPhone: p.phone, eventID: event, stage: stage, reason: p.salesStageReason ?? "", credentials: credentials)
                try engine.confirmDatabaseStage(p.id, eventID: event)
            }
            data = engine.workspace
            databaseStatus = "BD conectada · \(rows.count) fichas recientes" + (rows.count == 100 ? " · lectura parcial" : "")
            if !page.tagsAvailable { databaseStatus += " · etiquetas pendientes de habilitar" }
        } catch { databaseStatus = "BD pendiente: " + error.localizedDescription; data = engine.workspace }
    }
    func registerDatabase(_ p: Prospect, name: String, business: DatabaseBusiness) async throws {
        guard !databaseBusy, let credentials = databaseCredentials, let engine else { throw WorkflowError.blocked("Conectá la BD y esperá a que termine la sincronización.") }
        guard p.verified, !p.demo else { throw WorkflowError.blocked("Verificá el teléfono real antes de registrar el prospecto.") }
        databaseBusy = true; defer { databaseBusy = false }
        let id = try await database.register(name: name, phone: p.phone, businessID: business.id, credentials: credentials)
        try engine.linkDatabase(p.id, databaseID: id, expectedPhone: p.phone, name: name, business: business.name)
        data = engine.workspace
        databaseStatus = "Prospecto #\(id) registrado y verificado en la BD"
    }
    func publishCurrentReview() async {
        guard !remoteBusy,let engine,let draft=currentDraft else{return}
        guard api.signedIn else{showConnection=true;return}
        remoteBusy=true;defer{remoteBusy=false}
        do {
            await sync()
            guard let root=storage?.directory, BrowserSendBroker(root:root).enabled() else {throw WorkflowError.blocked("Habilitá los envíos aprobados en Conectar canales antes de pedir una aprobación para enviar.")}
            let remote=try engine.prepareRemoteReview(draft.id,sendOnApproval:true)
            data=engine.workspace
            // If a prior attempt timed out, read the same id/revision before publishing again.
            let receipt:RemoteReceipt
            do {receipt=try await api.receipt(remote)}
            catch let problem as APIProblem where problem.status==404 {receipt=try await api.publish(remote,objective:draft.objective)}
            try engine.recordRemoteReceipt(remote.id,receipt:receipt);data=engine.workspace
            mobileStatus="Propuesta publicada en XPortal Mobile"
        } catch {self.error=error.localizedDescription;mobileStatus="No se pudo confirmar la publicación"}
    }
    var approvedSendingEnabled: Bool { storage.map { BrowserSendBroker(root: $0.directory).enabled() } ?? false }
    func approveAndSend() async {
        guard !sendingBusy, let engine, let storage, let draft = currentDraft else { return }
        sendingBusy = true; sendStatus = "Comprobando destinatario…"
        defer { sendingBusy = false; data = engine.workspace }
        do {
            ingestBrowserInbox()
            let review = try engine.review(draft.id)
            let transport = BrowserSendTransport(root: storage.directory)
            do { _ = try await transport.verify(review: review) }
            catch {
                guard error.localizedDescription.hasPrefix("Esperando") else { throw error }
                if let p = try? engine.prospect(review.prospectID) { try ChromeSalesAdapter.conversation(phone: p.phone) }
                sendStatus = "Esperando WhatsApp Ventas…"
                let deadline = Date().addingTimeInterval(15)
                while Date() < deadline {
                    try await Task.sleep(nanoseconds: 500_000_000)
                    ingestBrowserInbox()
                    if (try? await transport.verify(review: review)) != nil { break }
                }
            }
            try await engine.sendApproved(review, explicitApproval: true, transport: transport)
            data = engine.workspace
            sendStatus = engine.workspace.operations.last(where: { $0.review.draftID == draft.id })?.state == .sent ? "Mensaje enviado por WhatsApp Ventas" : "Revisá el resultado del envío."
        } catch { sendStatus = error.localizedDescription }
    }
    func sendApprovedOperation(_ id: UUID) async {
        guard !sendingBusy, let engine, let storage else { return }
        sendingBusy = true; sendStatus = "Enviando la revisión aprobada…"
        defer { sendingBusy = false; data = engine.workspace }
        do { try await engine.sendPreviouslyApproved(id, transport: BrowserSendTransport(root: storage.directory)); sendStatus = "Resultado de envío actualizado" }
        catch { sendStatus = error.localizedDescription }
    }
    func resumeApprovedSends() async {
        guard !sendingBusy, approvedSendingEnabled, let engine else { return }
        guard let remote = engine.workspace.remoteReviews?.first(where: { r in
            r.sendOnApproval == true && r.state == "approved" && engine.workspace.operations.contains(where: { $0.id == r.id && $0.state == .awaitingManual })
        }), let p = try? engine.prospect(remote.review.prospectID), !p.contactSuppressed else { return }
        // Verification precedes any durable send attempt. Waiting for Chrome does not consume the approval.
        guard let storage else { return }
        do {
            _ = try engine.approvedContent(remote.id)
            _ = try await BrowserSendTransport(root: storage.directory).verify(review: remote.review)
            await sendApprovedOperation(remote.id)
        } catch {
            guard error.localizedDescription.hasPrefix("Esperando") || error.localizedDescription.contains("lectura del canal está desactualizada") else { sendStatus = error.localizedDescription; return }
            sendStatus = "Aprobado en el celular · esperando WhatsApp Ventas"
            if lastAutomaticOpen[p.id].map({ Date().timeIntervalSince($0) > 90 }) ?? true {
                lastAutomaticOpen[p.id] = Date()
                do { try ChromeSalesAdapter.conversation(phone: p.phone) } catch { sendStatus = "Aprobado en el celular · abrí WhatsApp Ventas para continuar" }
            }
        }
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
                if lastVerified == nil || input.observedAt > lastVerified! { lastVerified = input.observedAt }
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
    func stageFilterLabel(_ stage: SalesStage) -> String {
        let count = data.prospects.filter { $0.salesStage == stage && (!$0.demo || showDemo) }.count
        return "\(stage.title) (\(count))"
    }
    var prospects: [Prospect] {
        data.prospects.filter { p in
            let d = data.drafts.last { $0.prospectID == p.id }
            let matches = search.isEmpty || "\(p.name) \(p.phone) \(p.id) \(p.business) \(p.salesStage?.title ?? "")".localizedCaseInsensitiveContains(search)
            let include: Bool
            if section.hasPrefix("Estado:") {
                include = p.salesStage?.rawValue == String(section.dropFirst(7))
            } else { switch section {
            case "Por revisar": include = !p.contactSuppressed && (d?.state == .draft || d?.state == .awaitingManual || d?.state == .uncertain)
            case "Sin responder": include = p.messages.last?.incoming == true && !p.contactSuppressed
            case "Seguimientos": include = !p.contactSuppressed && p.taskState == "Pendiente" && p.nextFollowUp.map { $0 < Cordoba.calendar.startOfDay(for: Date()).addingTimeInterval(86400) } == true
            default: include = true
            } }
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
        for p in data.prospects where !p.contactSuppressed && p.taskState == "Pendiente" {
            guard let date = p.nextFollowUp, date > Date() else { continue }
            let content = UNMutableNotificationContent(); content.title = "Workflow Ventas"; content.body = "Tenés un seguimiento para revisar. Abrí la bandeja."; content.sound = .default
            var dc = Cordoba.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date); dc.timeZone = Cordoba.calendar.timeZone
            center.add(UNNotificationRequest(identifier: "followup-\(p.id)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: false)))
        }
    }
}

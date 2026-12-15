import SwiftUI
import AppKit
import UserNotifications
import WorkflowCore

@MainActor final class AppModel: ObservableObject {
    @Published var data = Workspace()
    @Published var error: String?
    @Published var selectedID: String? = nil
    @Published var section = "Sin responder"
    @Published var inboxHistory = false
    @Published var inboxPage = 0
    @Published var tagFilters: Set<String> = []
    @Published var tagMatch: TagMatch = .any
    @Published var responseFilter: ConversationResponseState?
    @Published var stageFilters: Set<SalesStage> = []
    @Published var filterFrom: Date?
    @Published var filterThrough: Date?
    @Published var pageSize = [10,20,50,100].contains(UserDefaults.standard.integer(forKey: "conversationsPerPage")) ? UserDefaults.standard.integer(forKey: "conversationsPerPage") : 20
    @Published var search = ""
    @Published var showDemo = false
    @Published var notifications = UserDefaults.standard.bool(forKey: "followUpNotifications")
    @Published var connectionStatus = "Ingresá a XPortal para conectar Ventas"
    @Published var lastVerified: Date?
    @Published var readerStatus = "Lectura automática esperando WhatsApp"
    @Published var mobileStatus = "Sin conectar"
    @Published var connecting = false
    @Published var showConnection = false
    @Published var remoteBusy = false
    @Published var sendingBusy = false
    @Published var sendStatus = ""
    private var sendingProspectID: String?
    @Published var databaseStatus = "BD sin conectar"
    @Published var databaseConfigured = false
    @Published var databaseBusy = false
    @Published var databaseSaved = false
    @Published var databaseTagsAvailable = false
    @Published var summaryProblems: [String: String] = [:]
    @Published var sessionPersistenceNote = ""
    private var databaseLinkCursor = 0
    private var lastDatabaseSync = Date.distantPast
    private var lastAPISync = Date.distantPast
    private var databaseRestoreAllowed = true
    private(set) var databaseCredentials: DatabaseCredentials?
    let database = DirectSalesDatabase()
    let api: SalesAPI
    private var syncTask: Task<Void,Never>?
    private var liveTask: Task<Void,Never>?
    private var browserInboxSeen: [String:Date] = [:]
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
                guard credentials.useManagedTunnel != true else {
                    self?.databaseStatus = "SSH retirado · configurá la conexión directa con TLS"
                    return
                }
                self?.databaseCredentials = credentials; self?.databaseConfigured = true; self?.databaseSaved = true
            }
        }
        syncTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(nanoseconds:30_000_000_000)
            }
        }
        liveTask=Task { [weak self] in
            while !Task.isCancelled {
                self?.ingestBrowserInbox();self?.requestSelectedRefresh()
                try? await Task.sleep(nanoseconds:5_000_000_000)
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
        requestSelectedRefresh()
        if databaseConfigured && Date().timeIntervalSince(lastDatabaseSync)>=30 {lastDatabaseSync=Date();await syncDatabase()}
        guard api.signedIn else {connectionStatus=databaseConfigured ? databaseStatus : "WhatsApp local activo · XPortal sin conectar";return}
        guard Date().timeIntervalSince(lastAPISync)>=30 else{return}
        lastAPISync=Date()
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
        } catch {connectionStatus=databaseConfigured ? databaseStatus + " · aprobación móvil pendiente" : error.localizedDescription}
    }
    func requestSelectedRefresh() {
        guard let storage else{return}
        let url=storage.directory.appendingPathComponent("browser-reader-focus.json")
        guard !showConnection,section != "Integraciones",section != "Envíos e historial",let p=(sendingProspectID.flatMap { id in data.prospects.first { $0.id == id } } ?? selected),p.channel == .whatsapp,p.verified,!p.demo,WorkflowEngine.validPhone(p.phone)else{try? FileManager.default.removeItem(at:url);return}
        do {
            let value:[String:Any]=["phone":p.phone,"expiresAt":Date().addingTimeInterval(20).timeIntervalSince1970]
            try JSONSerialization.data(withJSONObject:value).write(to:url,options:.atomic)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        }catch{self.error="No se pudo pedir la actualización de este chat."}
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
            try engine.enrichObservedContacts()
            let candidates=engine.workspace.prospects.filter { !$0.demo && $0.verified && $0.sourceID != nil && $0.databaseProspectID == nil && !$0.contactSuppressed }
            let offset=candidates.isEmpty ? 0 : databaseLinkCursor % candidates.count
            let batch=Array((Array(candidates.dropFirst(offset))+Array(candidates.prefix(offset))).prefix(10))
            databaseLinkCursor=offset+batch.count
            var pendingIssues=0
            var catalog: [DatabaseBusiness]?
            for p in batch {
                do {
                    if let existing=try await database.uniqueExistingProspect(phone:p.phone,credentials:credentials) {
                        try engine.linkDatabase(p.id,databaseID:existing.id,expectedPhone:p.phone,name:existing.name,business:existing.business)
                    } else {
                        let facts=ContactFacts(p)
                        guard let name=facts.name,facts.business != nil else{continue}
                        if catalog==nil{catalog=try await database.businesses(credentials)}
                        guard let businessID=facts.businessID(in:catalog ?? [])else{continue}
                        let id=try await database.register(name:name,phone:p.phone,businessID:businessID,credentials:credentials)
                        try engine.linkDatabase(p.id,databaseID:id,expectedPhone:p.phone,name:name,business:facts.business ?? p.business)
                    }
                }catch{pendingIssues+=1}
            }
            try engine.importDatabaseProspects(rows)
            try engine.classifyObservedConversations()
            try engine.refreshConversationSummaries()
            try engine.refreshUntouchedSuggestions()
            // Persisted event IDs reconcile uncertain responses before another insert.
            for p in engine.workspace.prospects.filter({ page.tagsAvailable && !$0.demo && $0.databaseProspectID != nil && $0.salesStageEventID != nil && $0.salesStageEventID != $0.databaseStageEventID }).prefix(10) {
                guard let id = p.databaseProspectID, let event = p.salesStageEventID, let stage = p.salesStage else { continue }
                do {
                    try await database.recordStage(databaseID: id, expectedPhone: p.phone, eventID: event, stage: stage, reason: p.salesStageReason ?? "", credentials: credentials)
                    try engine.confirmDatabaseStage(p.id, eventID: event)
                }catch{pendingIssues+=1}
            }
            for p in engine.workspace.prospects.filter({ !$0.demo && $0.verified && $0.databaseProspectID != nil && $0.conversationSummary != nil && $0.conversationSummary?.eventID != $0.databaseSummaryEventID }).prefix(10) {
                guard let id = p.databaseProspectID, let summary = p.conversationSummary else { continue }
                do {
                    try await database.recordSummary(databaseID: id, expectedPhone: p.phone, summary: summary, credentials: credentials)
                    try engine.confirmDatabaseSummary(p.id, eventID: summary.eventID)
                    summaryProblems[p.id] = nil
                } catch { pendingIssues += 1; summaryProblems[p.id] = error.localizedDescription }
            }
            data = engine.workspace
            databaseStatus = "BD conectada · \(rows.count) fichas recientes" + (rows.count == 100 ? " · lectura parcial" : "")
            if pendingIssues>0{databaseStatus += " / \(pendingIssues) fichas pendientes de revisar"}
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
    func refreshContextSummary(_ id: String) {
        run { try $0.refreshConversationSummary(id) }
        if databaseConfigured { Task { await syncDatabase() } }
    }
    func saveContextSummary(_ id: String, text: String) {
        run { try $0.editConversationSummary(id, text: text) }
        if databaseConfigured { Task { await syncDatabase() } }
    }
    func approveAndSend() async {
        guard !sendingBusy, let engine, let storage, let draft = currentDraft else { return }
        let displayedText = draft.text, displayedRevision = draft.revision
        let displayedIsDemo = selected?.demo != false
        sendingBusy = true; sendingProspectID = draft.prospectID; sendStatus = "Comprobando conversación…"
        defer { sendingBusy = false; sendingProspectID = nil; data = engine.workspace; requestSelectedRefresh() }
        do {
            guard !displayedIsDemo else { throw WorkflowError.blocked("Es una demostración: no se envían mensajes reales.") }
            // A click on Enviar authorizes only this displayed revision. No scheduler calls this method.
            let broker = BrowserSendBroker(root: storage.directory)
            var binding = try broker.binding()
            guard binding["profile"]as?String == "Ventas", binding["instanceId"]is String else { throw WorkflowError.blocked("Vinculá la extensión de Ventas antes de enviar.") }
            if binding["allowSending"]as?Bool != true {
                binding["allowSending"] = true; binding["sendEnabledAt"] = Date().timeIntervalSince1970
                let url = storage.directory.appendingPathComponent("browser-binding.json")
                try JSONSerialization.data(withJSONObject: binding).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            requestSelectedRefresh()
            ingestBrowserInbox()
            let review = try engine.review(draft.id)
            guard review.text == displayedText, review.revision == displayedRevision else { throw WorkflowError.blocked("La propuesta cambió. Revisá el texto actualizado antes de enviar.") }
            let transport = BrowserSendTransport(root: storage.directory)
            let deadline = Date().addingTimeInterval(40)
            while true {
                do { _ = try await transport.verify(review: review); break }
                catch {
                    guard error.localizedDescription.hasPrefix("Esperando"), Date() < deadline else { throw error }
                    sendStatus = "Actualizando el chat antes de enviar…"
                    try await Task.sleep(nanoseconds: 500_000_000)
                    ingestBrowserInbox(); requestSelectedRefresh()
                    let current = try engine.draft(draft.id)
                    guard current.text == displayedText, current.revision == displayedRevision, !current.stale else { throw WorkflowError.blocked("Llegó información nueva. Tu texto se conservó; revisalo antes de enviar.") }
                }
            }
            sendStatus = "Enviando…"
            try await engine.sendApproved(review, explicitApproval: true, transport: transport)
            let state = engine.workspace.operations.last(where: { $0.review.draftID == draft.id })?.state
            sendStatus = state == .sent ? "Mensaje enviado" : state == .failed ? "No se inició el envío. Revisá el resultado." : "Resultado por comprobar. No se reintentará automáticamente."
        } catch { sendStatus = error.localizedDescription }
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
        if let bytes=try? Data(contentsOf:storage.directory.appendingPathComponent("browser-reader-status.json")),
           let status=try? JSONSerialization.jsonObject(with:bytes)as?[String:Any],let state=status["state"]as?String,
           let at=status["at"]as?Double,Date().timeIntervalSince1970-at<45 {
            readerStatus=state + " / " + String(status["observed"]as?Int ?? 0) + " chats detectados"
        } else {readerStatus="Lectura automática esperando WhatsApp"}
        let folder=storage.directory.appendingPathComponent("browser-inbox")
        guard let urls=try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) else{return}
        let changed=urls.filter{$0.pathExtension=="json"}.compactMap {url -> (URL,Date)? in
            guard let values=try? url.resourceValues(forKeys:[.contentModificationDateKey]),let date=values.contentModificationDate,browserInboxSeen[url.path] != date else{return nil}
            return(url,date)
        }.sorted{$0.1>$1.1}
        for (url,modified) in changed.prefix(30) {
            do {
                let bytes=try Data(contentsOf:url)
                guard bytes.count<1_000_000 else{continue}
                let input=try SalesAPI.decoder().decode(InputConversation.self,from:bytes)
                guard input.channel == .whatsapp,input.account=="Ventas" else{continue}
                try engine.synchronize(input)
                browserInboxSeen[url.path]=modified
                if lastVerified == nil || input.observedAt > lastVerified! { lastVerified = input.observedAt }
            } catch {continue}
        }
        do {try engine.enrichObservedContacts();try engine.classifyObservedConversations();try engine.refreshConversationSummaries();try engine.refreshUntouchedSuggestions()}
        catch {self.error="No se pudo completar la clasificación local: " + error.localizedDescription}
        data=engine.workspace
        if selected == nil || selected?.demo == true,let first=prospects.first{selectedID=first.id}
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
    var inboxQuery: ConversationQuery {
        var query = ConversationQuery()
        query.unansweredOnly = !inboxHistory; query.search = search; query.tags = tagFilters
        query.tagMatch = tagMatch; query.responseState = responseFilter; query.salesStages = stageFilters
        query.from = filterFrom; query.through = filterThrough; query.showDemo = showDemo
        return query
    }
    var prospects: [Prospect] { inboxQuery.results(in: data.prospects) }
    var pagination: ConversationPage { ConversationPage(total: prospects.count, size: pageSize, index: inboxPage) }
    var pagedProspects: [Prospect] { Array(prospects[pagination.range]) }
    var availableTags: [String] { Set(data.prospects.filter { !$0.demo || showDemo }.flatMap { $0.conversationTags }).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    var hasInboxFilters: Bool { !tagFilters.isEmpty || responseFilter != nil || !stageFilters.isEmpty || filterFrom != nil || filterThrough != nil }
    func resetInboxFilters() {
        tagFilters = []; stageFilters = []; responseFilter = nil; filterFrom = nil; filterThrough = nil
    }
    func reconcileInbox(resetPage: Bool = false) {
        if resetPage { inboxPage = 0 }
        inboxPage = pagination.index
        let visible = pagedProspects
        if !visible.contains(where: { $0.id == selectedID }) { selectedID = visible.first?.id }
        requestSelectedRefresh()
    }
    func selectInbox(history: Bool) {
        inboxHistory = history; section = history ? "Historial" : "Sin responder"
        // The tab must not retain an incompatible response-state filter.
        if !history && responseFilter != .unanswered { responseFilter = nil }
        reconcileInbox(resetPage: true)
    }
    func setPageSize(_ value: Int) {
        guard [10,20,50,100].contains(value) else { return }
        pageSize = value; UserDefaults.standard.set(value, forKey: "conversationsPerPage")
        reconcileInbox(resetPage: true)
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

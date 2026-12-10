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
    @Published var notifications = UserDefaults.standard.bool(forKey: "followUpNotifications")
    let storage: FileStorage?
    let engine: WorkflowEngine?
    init() {
        do {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Workflow Ventas")
            let store = try FileStorage(directory: directory)
            let core = try WorkflowEngine(storage: store, seed: true)
            storage = store; engine = core; data = core.workspace; selectedID = data.prospects.first?.id
        } catch { storage = nil; engine = nil; self.error = error.localizedDescription }
    }
    func run(_ action: (WorkflowEngine) throws -> Void) {
        guard let engine else { return }
        do { try action(engine); data = engine.workspace; refreshNotifications() } catch { self.error = error.localizedDescription }
    }
    var selected: Prospect? { data.prospects.first { $0.id == selectedID } }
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
            return include && matches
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

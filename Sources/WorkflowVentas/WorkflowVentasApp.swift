import SwiftUI
import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .sound]) }
}
@main struct WorkflowVentasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Workflow Ventas", id: "main") { MainView().environmentObject(model).frame(minWidth: 1120, minHeight: 720) }
            .defaultSize(width: 1360, height: 860)
        MenuBarExtra("Workflow Ventas", systemImage: "bubble.left.and.text.bubble.right.fill") { MenuContent().environmentObject(model) }
        Settings { SettingsView().environmentObject(model).frame(width: 640, height: 560) }
    }
}
struct MenuContent: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Button("Abrir Workflow Ventas") { openWindow(id: "main"); NSApplication.shared.activate(ignoringOtherApps: true) }
        Text("\(model.data.drafts.filter { $0.state == .draft }.count) mensajes por revisar")
        Divider()
        Button("Salir") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
    }
}

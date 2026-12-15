import SwiftUI
import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // launchd may start the executable without LaunchServices supplying the Dock image.
        if let url=Bundle.main.url(forResource:"XSoft",withExtension:"icns"),let icon=NSImage(contentsOf:url) {
            NSApplication.shared.applicationIconImage=icon
        }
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
        WindowGroup("Workflow Ventas", id: "main") { MainView().disclosureGroupStyle(FullWidthDisclosureStyle()).font(.system(size: 17)).environmentObject(model).frame(minWidth: 1080, minHeight: 660) }
            .defaultSize(width: 1240, height: 790)
        MenuBarExtra { MenuContent().environmentObject(model) } label: { Image(nsImage: XSoftBrand.menuMark).accessibilityLabel("Workflow Ventas · XSoft") }
        Settings { SettingsView().disclosureGroupStyle(FullWidthDisclosureStyle()).font(.system(size: 17)).environmentObject(model).frame(width: 680, height: 600) }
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

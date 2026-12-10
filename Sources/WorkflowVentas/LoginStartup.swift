import Foundation

/// Per-user launch agent: starts at login, restarts crashes, honors an explicit Quit.
enum LoginStartup {
    static let label = "com.xsoft.workflow-ventas.login"
    static var file: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var configured: Bool {
        guard let bytes = try? Data(contentsOf: file),
              let plist = try? PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any],
              let arguments = plist["ProgramArguments"] as? [String] else { return false }
        return plist["Label"] as? String == label && plist["RunAtLoad"] as? Bool == true && arguments.first == Bundle.main.executablePath
    }
    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            guard Bundle.main.bundleURL.pathExtension == "app", let executable = Bundle.main.executablePath else { throw NSError(domain: label, code: 1, userInfo: [NSLocalizedDescriptionKey: "Instalá la app antes de activar el inicio automático."]) }
            let plist: [String: Any] = ["Label": label, "ProgramArguments": [executable], "RunAtLoad": true,
                "KeepAlive": ["SuccessfulExit": false], "ThrottleInterval": 10,
                "LimitLoadToSessionType": "Aqua", "ProcessType": "Interactive", "StandardOutPath": "/dev/null", "StandardErrorPath": "/dev/null"]
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try bytes.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } else if FileManager.default.fileExists(atPath: file.path) {
            // Current process remains available; removing the file disables future login starts.
            try FileManager.default.removeItem(at: file)
        }
    }
}

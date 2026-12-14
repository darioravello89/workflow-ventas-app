import Foundation

/// Dedicated, host-pinned OpenSSH connection. No SQL password is passed to SSH.
public actor SalesDatabaseTunnel {
    public static let shared = SalesDatabaseTunnel()
    public static let localPort = 15405
    private struct Profile: Decodable {
        var host: String; var port: Int; var user: String
        var serverFingerprint: String; var clientFingerprint: String
    }
    private let root: URL
    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Workflow Ventas/ssh")
    }
    private func run(_ executable: String, _ arguments: [String], capture: Bool = false) throws -> (Int32, String) {
        let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = capture ? pipe : FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: timeout)
        process.waitUntilExit(); timeout.cancel()
        let output = capture ? String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) : ""
        return (process.terminationStatus, output)
    }
    public func ensure(databaseHost: String, databasePort: Int) throws -> Int {
        let fm = FileManager.default
        for name in ["config.json", "known_hosts", "database-tunnel-key", "database-tunnel-key.pub"] {
            let path = root.appendingPathComponent(name).path
            let attributes = try fm.attributesOfItem(atPath: path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
                  ((attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0) & 0o077 == 0 else {
                throw WorkflowError.blocked("Revisá los permisos de los archivos del túnel de esta Mac.")
            }
        }
        let profile = try JSONDecoder().decode(Profile.self, from: Data(contentsOf: root.appendingPathComponent("config.json")))
        guard profile.host == databaseHost, databasePort == 3306, profile.port == 22,
              profile.host.range(of: "^[A-Za-z0-9][A-Za-z0-9.-]+$", options: .regularExpression) != nil,
              profile.user.range(of: "^[A-Za-z0-9_][A-Za-z0-9_-]+$", options: .regularExpression) != nil else {
            throw WorkflowError.blocked("El túnel autorizado no corresponde a este servidor de BD.")
        }
        let key = root.appendingPathComponent("database-tunnel-key").path
        let known = root.appendingPathComponent("known_hosts").path
        let server = try run("/usr/bin/ssh-keygen", ["-lf", known], capture: true)
        let client = try run("/usr/bin/ssh-keygen", ["-lf", key + ".pub"], capture: true)
        guard server.0 == 0, client.0 == 0,
              server.1.split(whereSeparator: \.isWhitespace).contains(Substring(profile.serverFingerprint)),
              client.1.split(whereSeparator: \.isWhitespace).contains(Substring(profile.clientFingerprint)) else {
            throw WorkflowError.blocked("La identidad SSH no coincide con el túnel autorizado.")
        }
        let socket = root.appendingPathComponent("database-control.sock").path
        let base = ["-S", socket, "-i", key, "-oIdentitiesOnly=yes", "-oBatchMode=yes", "-oUseKeychain=no",
                    "-oPasswordAuthentication=no", "-oKbdInteractiveAuthentication=no", "-oStrictHostKeyChecking=yes",
                    "-oHostKeyAlgorithms=ecdsa-sha2-nistp256", "-o", "UserKnownHostsFile=\"" + known + "\"",
                    "-oConnectTimeout=8", "-p", String(profile.port), "-l", profile.user]
        if try run("/usr/bin/ssh", base + ["-O", "check", profile.host]).0 == 0 { return Self.localPort }
        let result = try run("/usr/bin/ssh", base + ["-M", "-fNT", "-L", "127.0.0.1:\(Self.localPort):127.0.0.1:3306",
                            "-oExitOnForwardFailure=yes", "-oServerAliveInterval=20", "-oServerAliveCountMax=2", profile.host])
        guard result.0 == 0 else { throw WorkflowError.blocked("No se pudo abrir el túnel SSH autorizado. Revisá la conexión a Internet y el acceso de esta Mac.") }
        return Self.localPort
    }
}

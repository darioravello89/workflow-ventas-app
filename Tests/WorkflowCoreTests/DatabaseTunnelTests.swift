import XCTest
@testable import WorkflowCore

final class DatabaseTunnelTests: XCTestCase {
    func testExistingCredentialsKeepVerifiedTLSAsDefault() throws {
        let data = Data(#"{"host":"example.com","port":3306,"password":"synthetic","certificateAuthority":""}"#.utf8)
        let credentials = try JSONDecoder().decode(DatabaseCredentials.self, from: data)
        XCTAssertNotEqual(credentials.useManagedTunnel, true)
        var migrated = credentials; migrated.useManagedTunnel = true
        XCTAssertEqual(try JSONDecoder().decode(DatabaseCredentials.self, from: JSONEncoder().encode(migrated)), migrated)
    }
    func testTunnelRefusesDifferentDatabaseBeforeLaunchingSSH() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: root) }
        let config = #"{"host":"approved.example","port":22,"user":"sales","serverFingerprint":"synthetic","clientFingerprint":"synthetic"}"#
        for name in ["config.json", "known_hosts", "database-tunnel-key", "database-tunnel-key.pub"] {
            XCTAssertTrue(fm.createFile(atPath: root.appendingPathComponent(name).path, contents: Data((name == "config.json" ? config : "synthetic").utf8), attributes: [.posixPermissions: 0o600]))
        }
        do {
            _ = try await SalesDatabaseTunnel(root: root).ensure(databaseHost: "other.example", databasePort: 3306)
            XCTFail("Must reject a different destination")
        } catch { XCTAssertTrue(error.localizedDescription.contains("no corresponde")) }
    }
}

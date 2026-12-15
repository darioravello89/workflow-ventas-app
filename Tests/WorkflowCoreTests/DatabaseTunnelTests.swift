import XCTest
@testable import WorkflowCore

final class DatabaseTunnelTests: XCTestCase {
    func testLegacyCredentialsCannotReenableRemovedSSHAccess() throws {
        let json = #"{"host":"db.example","port":3306,"password":"fixture-only","certificateAuthority":"","useManagedTunnel":true}"#
        let old = try JSONDecoder().decode(DatabaseCredentials.self,from:Data(json.utf8))
        XCTAssertThrowsError(try old.validate())
        let direct = DatabaseCredentials(host:"db.example",password:"fixture-only")
        XCTAssertNoThrow(try direct.validate())
        XCTAssertNotEqual(direct.useManagedTunnel,true)
    }
    func testOldTunnelFlagCannotBypassTLSVerification() async throws {
        struct NoTLS: SalesSQLRunner {
            func execute(_ sql: String, credentials: DatabaseCredentials) async throws -> String {
                "vendedor@%\nSsl_cipher\t\n{\"engine\":\"InnoDB\"}\n{\"engine\":\"InnoDB\"}\n"
            }
        }
        let c = DatabaseCredentials(host:"db.example",password:"fixture-only",useManagedTunnel:true)
        do { try await DirectSalesDatabase(runner:NoTLS()).test(c);XCTFail("Aceptó una conexión sin TLS") } catch {}
    }
}

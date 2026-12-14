import XCTest
@testable import WorkflowCore

private actor SQLSpy: SalesSQLRunner {
    var statements: [String] = []
    let response: String
    init(_ response: String = "") { self.response = response }
    func execute(_ sql: String, credentials: DatabaseCredentials) async throws -> String { statements.append(sql); return response }
}
final class DirectDatabasePolicyTests: XCTestCase {
    func testInvalidIdentityCannotReachDatabase() async throws {
        let runner = SQLSpy(), db = DirectSalesDatabase(runner: runner)
        let credentials = DatabaseCredentials(host: "localhost", password: "fixture-only")
        do { _ = try await db.register(name: "", phone: "123", businessID: 0, credentials: credentials); XCTFail() } catch {}
        let statements = await runner.statements
        XCTAssertTrue(statements.isEmpty)
        XCTAssertThrowsError(try DatabaseCredentials(host: "--host=another", password: "fixture-only").validate())
        XCTAssertThrowsError(try DatabaseCredentials(host: "localhost", password: "").validate())
    }
    func testWrongAccountMissingTLSAndNonTransactionalTablesAreRejected() async throws {
        let c = DatabaseCredentials(host: "localhost", password: "fixture-only")
        for response in ["root@localhost\nSsl_cipher\tTLS_AES_256\n", "vendedor@localhost\nSsl_cipher\t\n", "vendedor@localhost\nSsl_cipher\tTLS_AES_256\n{\"engine\":\"MyISAM\"}\n{\"engine\":\"InnoDB\"}\n"] {
            do { try await DirectSalesDatabase(runner: SQLSpy(response)).test(c); XCTFail("Aceptó una conexión fuera del contrato") } catch {}
        }
    }
}

@MainActor final class SessionRestoreTests: XCTestCase {
    func testDelayedRestoreCannotUndoLogout() async throws {
        let api = SalesAPI()
        try await api.logout()
        api.restoreSession(SalesTokens(accessToken: "fixture-only", refreshToken: "fixture-only"))
        XCTAssertFalse(api.signedIn)
    }
}

private actor MissingTagPermissionSQL: SalesSQLRunner {
    var statements: [String] = []
    func execute(_ sql: String, credentials: DatabaseCredentials) async throws -> String {
        statements.append(sql)
        if sql.contains("t_emp_ProspectoEtiqueta") { throw WorkflowError.blocked("Falta un permiso de prospectos para vendedor. Revisá el script de permisos.") }
        return "{\"id\":1,\"name\":\"Ficticio\",\"phone\":\"5491155550000\",\"business\":\"Prueba\",\"stage\":\"Nuevo\"}\n"
    }
}
final class DatabasePartialAccessTests: XCTestCase {
    func testMissingTagPermissionStillAllowsVerifiedProspectReading() async throws {
        let runner = MissingTagPermissionSQL()
        let page = try await DirectSalesDatabase(runner: runner).prospectSnapshot(DatabaseCredentials(host: "localhost", password: "fixture-only"))
        XCTAssertEqual(page.items.count, 1); XCTAssertFalse(page.tagsAvailable)
        let statements = await runner.statements
        XCTAssertEqual(statements.count, 2)
        XCTAssertTrue(statements.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("SELECT") })
    }
}

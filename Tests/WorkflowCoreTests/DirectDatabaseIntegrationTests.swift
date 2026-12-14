import XCTest
@testable import WorkflowCore

final class DirectDatabaseIntegrationTests: XCTestCase {
    func testExactUniqueExistingMatchAndAmbiguity() async throws {
        let c = try await fixture(), db = DirectSalesDatabase()
        let id = try await db.register(name: "Ana", phone: "5491155550199", businessID: 1, credentials: c)
        let match = try await db.uniqueExistingProspect(phone: "5491155550199", credentials: c)
        XCTAssertEqual(match?.id, id)
        let duplicate = try await db.uniqueExistingProspect(phone: "5491155558888", credentials: c)
        let otherSeller = try await db.uniqueExistingProspect(phone: "5491155559999", credentials: c)
        XCTAssertNil(duplicate); XCTAssertNil(otherSeller)
    }
    private func fixture() async throws -> DatabaseCredentials {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["WORKFLOW_TEST_DB_ROOT"], let port = Int(env["WORKFLOW_TEST_DB_PORT"] ?? "") else { throw XCTSkip("Ejecutar scripts/test-direct-database.py para la BD descartable.") }
        let root = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        guard ["/tmp", "/private/tmp"].contains(root.deletingLastPathComponent().path) else { throw WorkflowError.blocked("Directorio de fixture no permitido: \(root.path)") }
        guard root.lastPathComponent.hasPrefix("wv-db-"), port >= 49152 else { throw WorkflowError.blocked("Fixture fuera del entorno descartable: \(port)") }
        let credentials = DatabaseCredentials(host: "127.0.0.1", port: port, password: "workflow-local-fixture-only", certificateAuthority: root.appendingPathComponent("ca.crt").path)
        let actual = try await LocalMariaDBRunner().execute("SELECT @@datadir;", credentials: credentials)
        guard URL(fileURLWithPath: actual.trimmingCharacters(in: .whitespacesAndNewlines)).resolvingSymlinksInPath().path == root.appendingPathComponent("data").path else { throw WorkflowError.blocked("La conexión no pertenece al datadir descartable.") }
        return credentials
    }
    func testRealGrantsTLSRegistrationReplayAndBlockedHistory() async throws {
        let c = try await fixture(), db = DirectSalesDatabase()
        try await db.test(c)
        let name = "Ana'; DROP TABLE t_emp_Prospecto; --"
        let id = try await db.register(name: name, phone: "5491155550101", businessID: 1, credentials: c)
        let same = try await db.register(name: "No reemplazar", phone: "5491155550101", businessID: 1, credentials: c)
        XCTAssertEqual(id, same)
        let rows = try await db.prospects(c)
        XCTAssertEqual(rows.first(where: { $0.id == id })?.name, name)
        XCTAssertFalse(rows.contains(where: { $0.phone == "5491155559999" }))
        let runner = LocalMariaDBRunner()
        _ = try await runner.execute("UPDATE xsoft.t_emp_Prospecto SET Fecha_Proximo_Seguimiento='2030-01-01',Hora_Proximo_Seguimiento='10:00:00' WHERE ID_Prospecto=\(id);", credentials: c)
        let event = UUID()
        try await db.recordStage(databaseID: id, expectedPhone: "5491155550101", eventID: event, stage: .blocked, reason: "Bloqueo confirmado", credentials: c)
        try await db.recordStage(databaseID: id, expectedPhone: "5491155550101", eventID: event, stage: .blocked, reason: "Bloqueo confirmado", credentials: c)
        let check = try await runner.execute("SELECT COUNT(*) FROM xsoft.t_emp_ProspectoSeguimiento WHERE ID_Prospecto=\(id); SELECT Fecha_Proximo_Seguimiento IS NULL,ID_ProspectoEstado FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(id);", credentials: c)
        XCTAssertEqual(check.trimmingCharacters(in: .whitespacesAndNewlines), "1\n1\t1")
        do { _ = try await runner.execute("SELECT Clave_Fiscal FROM xsoft.t_emp_Prospecto LIMIT 1;", credentials: c); XCTFail("Acceso a clave fiscal") } catch {}
        do { _ = try await runner.execute("DELETE FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(id);", credentials: c); XCTFail("Permiso de borrado") } catch {}
    }
    func testAmbiguousForeignOwnerAndMismatchedIdentityAreNotModified() async throws {
        let c = try await fixture(), db = DirectSalesDatabase()
        for phone in ["5491155559999", "5491155558888"] {
            do { _ = try await db.register(name: "Ana", phone: phone, businessID: 1, credentials: c); XCTFail("Aceptó coincidencia ambigua o ajena") } catch {}
        }
        let id = try await db.register(name: "Ana", phone: "5491155550202", businessID: 1, credentials: c)
        do { try await db.recordStage(databaseID: id, expectedPhone: "5491155550000", eventID: UUID(), stage: .obsolete, reason: "Identidad distinta", credentials: c); XCTFail("Modificó identidad distinta") } catch {}
        let count = try await LocalMariaDBRunner().execute("SELECT COUNT(*) FROM xsoft.t_emp_ProspectoSeguimiento WHERE ID_Prospecto=\(id);", credentials: c)
        XCTAssertEqual(count.trimmingCharacters(in: .whitespacesAndNewlines), "0")
    }
    func testStateTagReplacesOnlyPreviousWorkflowTagAndOldReplayCannotRevertIt() async throws {
        let c = try await fixture(), db = DirectSalesDatabase(), runner = LocalMariaDBRunner()
        let phone = "5491155550404"
        let id = try await db.register(name: "Ana", phone: phone, businessID: 1, credentials: c)
        _ = try await runner.execute("INSERT INTO xsoft.t_emp_ProspectoEtiqueta (ID_Empresa,ID_UsuarioAmbito,Nombre,usuario_insert,fecha_insert) VALUES (1,405,'Mayorista','vendedor',NOW()); SET @custom=LAST_INSERT_ID(); INSERT INTO xsoft.t_emp_ProspectoEtiquetaRelacion (ID_Prospecto,ID_ProspectoEtiqueta,usuario_insert,fecha_insert) VALUES (\(id),@custom,'vendedor',NOW());", credentials: c)
        let first = UUID()
        try await db.recordStage(databaseID: id, expectedPhone: phone, eventID: first, stage: .interested, reason: "Interés confirmado", credentials: c)
        try await db.recordStage(databaseID: id, expectedPhone: phone, eventID: UUID(), stage: .customer, reason: "Compra confirmada", credentials: c)
        let tags = try await runner.execute("SELECT t.Nombre FROM xsoft.t_emp_ProspectoEtiquetaRelacion r JOIN xsoft.t_emp_ProspectoEtiqueta t ON t.ID_ProspectoEtiqueta=r.ID_ProspectoEtiqueta WHERE r.ID_Prospecto=\(id) ORDER BY t.Nombre;", credentials: c)
        XCTAssertEqual(tags.trimmingCharacters(in: .whitespacesAndNewlines), "Cliente\nMayorista")
        do { try await db.recordStage(databaseID: id, expectedPhone: phone, eventID: first, stage: .interested, reason: "Interés confirmado", credentials: c); XCTFail("Revirtió una etiqueta posterior") } catch {}
        let rows = try await db.prospects(c)
        XCTAssertEqual(rows.first(where: { $0.id == id })?.workflowTag, "Cliente")
        XCTAssertEqual(Set(rows.first(where: { $0.id == id })?.tags ?? []), ["Cliente", "Mayorista"])
    }
    func testConcurrentRegistrationsFromThisConnectorCreateOneProspect() async throws {
        let c = try await fixture(), db = DirectSalesDatabase()
        async let first = db.register(name: "Ana", phone: "5491155550303", businessID: 1, credentials: c)
        async let second = db.register(name: "Ana", phone: "5491155550303", businessID: 1, credentials: c)
        let ids = try await [first, second]
        XCTAssertEqual(ids[0], ids[1])
        let count = try await LocalMariaDBRunner().execute("SELECT COUNT(*) FROM xsoft.t_emp_Prospecto WHERE Telefono='5491155550303';", credentials: c)
        XCTAssertEqual(count.trimmingCharacters(in: .whitespacesAndNewlines), "1")
    }
    func testSummaryAppendsToNotesAndHistoryOncePreservingExistingNotesAndStage() async throws {
        let c=try await fixture(), db=DirectSalesDatabase(), runner=LocalMariaDBRunner(), phone="5491155550707"
        let id=try await db.register(name:"Ana",phone:phone,businessID:1,credentials:c)
        _=try await runner.execute("UPDATE xsoft.t_emp_Prospecto SET Notas='Nota previa del operador',Fecha_Proximo_Seguimiento='2030-01-01' WHERE ID_Prospecto=\(id);",credentials:c)
        let summary=ConversationSummary(text:"Tiene un minimarket. Pendiente confirmar la comunicación acordada.",sourceFingerprint:String(repeating:"a",count:64))
        try await db.recordSummary(databaseID:id,expectedPhone:phone,summary:summary,credentials:c)
        try await db.recordSummary(databaseID:id,expectedPhone:phone,summary:summary,credentials:c)
        let row=try await db.prospects(c).first(where:{$0.id==id})
        XCTAssertTrue(row?.notes?.contains("Nota previa del operador")==true)
        XCTAssertEqual(row?.notes.flatMap{ConversationSummary.latest(in:$0)}?.eventID,summary.eventID)
        let check=try await runner.execute("SELECT COUNT(*) FROM xsoft.t_emp_ProspectoSeguimiento WHERE ID_Prospecto=\(id); SELECT ID_ProspectoEstado,Fecha_Proximo_Seguimiento FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(id);",credentials:c)
        XCTAssertEqual(check.trimmingCharacters(in:.whitespacesAndNewlines),"1\n1\t2030-01-01")
        let newer=ConversationSummary(text:"Nueva situación",sourceFingerprint:String(repeating:"b",count:64))
        try await db.recordSummary(databaseID:id,expectedPhone:phone,summary:newer,credentials:c)
        do {try await db.recordSummary(databaseID:id,expectedPhone:phone,summary:summary,credentials:c);XCTFail("Confirmó un resumen antiguo como actual")} catch {}
        do {try await db.recordSummary(databaseID:id,expectedPhone:"5491155550000",summary:ConversationSummary(text:"No debe guardarse",sourceFingerprint:String(repeating:"c",count:64)),credentials:c);XCTFail("Modificó otra identidad")} catch {}
    }

}

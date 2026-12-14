import XCTest
@testable import WorkflowCore

@MainActor final class SalesStageTests: XCTestCase {
    private func core() throws -> (WorkflowEngine, MemoryStorage) {
        let storage = MemoryStorage()
        let engine = try WorkflowEngine(storage: storage)
        let p = Prospect(id: "sales-test", name: "Ana", phone: "5491155550000", verified: true, channel: .whatsapp, business: "Almacén", need: "Stock", messages: [ChatMessage(text: "Hola", incoming: true)])
        try engine.addProspect(p)
        return (engine, storage)
    }
    func testSuppressedStatesPersistCancelFollowUpsAndPreventApprovalAndReactivation() throws {
        for stage in [SalesStage.blocked, .obsolete] {
            let (e, storage) = try core()
            try e.schedule("sales-test", date: Date().addingTimeInterval(86400), note: "Revisar")
            try e.classify("sales-test", stage: stage, reason: "Operador confirmó la identidad o imposibilidad de contacto")
            let restarted = try WorkflowEngine(storage: storage)
            let p = try restarted.prospect("sales-test")
            XCTAssertEqual(p.salesStage, stage); XCTAssertTrue(p.contactSuppressed); XCTAssertNil(p.nextFollowUp)
            XCTAssertThrowsError(try restarted.schedule(p.id, date: Date(), note: "No debe programar"))
            XCTAssertThrowsError(try restarted.setDoNotContact(p.id, value: false))
            XCTAssertThrowsError(try restarted.review(restarted.workspace.drafts[0].id))
            try restarted.classify(p.id, stage: .consultation, reason: "Identidad resuelta por el operador")
            XCTAssertTrue(try restarted.prospect(p.id).contactSuppressed)
            try restarted.setDoNotContact(p.id, value: false)
            XCTAssertFalse(try restarted.prospect(p.id).contactSuppressed)
        }
    }
    func testSameClassificationIsIdempotentAndWaitingRequiresFutureDate() throws {
        let (e, _) = try core()
        XCTAssertThrowsError(try e.classify("sales-test", stage: .waiting, reason: "Apertura pendiente"))
        XCTAssertThrowsError(try e.classify("sales-test", stage: .obsolete, reason: " "))
        try e.schedule("sales-test", date: Date().addingTimeInterval(86400), note: "Apertura")
        try e.classify("sales-test", stage: .waiting, reason: "Apertura pendiente")
        let first = e.workspace
        try e.classify("sales-test", stage: .waiting, reason: "Apertura pendiente")
        XCTAssertEqual(first, e.workspace)
    }
    func testClassificationDiskFailureDoesNotPublishPartialState() throws {
        let (e, storage) = try core(); let before = e.workspace
        storage.fail = true
        XCTAssertThrowsError(try e.classify("sales-test", stage: .blocked, reason: "Confirmado"))
        XCTAssertEqual(before, e.workspace)
    }
    func testDatabaseImportDoesNotGuessIdentityOrOverwriteLocalDecisions() throws {
        let (e, _) = try core()
        try e.classify("sales-test", stage: .obsolete, reason: "Es otra persona")
        let row = DatabaseProspect(id: 33, name: "Otro nombre", phone: "+54 9 11 5555-0000", business: "Otro rubro", stage: "Prospecto nuevo")
        try e.importDatabaseProspects([row])
        let p = try e.prospect("sales-test")
        XCTAssertNil(p.databaseProspectID); XCTAssertEqual(p.name, "Ana"); XCTAssertTrue(p.contactSuppressed)
        XCTAssertEqual(p.salesStage, .obsolete)
        let event = try XCTUnwrap(p.salesStageEventID)
        try e.confirmDatabaseStage(p.id, eventID: UUID())
        XCTAssertNil(try e.prospect(p.id).databaseStageEventID)
        try e.confirmDatabaseStage(p.id, eventID: event)
        XCTAssertEqual(try e.prospect(p.id).databaseStageEventID, event)
    }
    func testOldWorkspacesDecodeWithoutClassificationAndNewDatabaseContactsAreUnverified() throws {
        let (e, _) = try core()
        let bytes = try JSONEncoder().encode(e.workspace)
        XCTAssertNil(try JSONDecoder().decode(Workspace.self, from: bytes).prospects[0].salesStage)
        try e.importDatabaseProspects([DatabaseProspect(id: 42, name: "Ana", phone: "5491155559999", business: "Almacén", stage: "Nuevo")])
        XCTAssertFalse(try e.prospect("db:42").verified)
        XCTAssertFalse(e.workspace.drafts.contains(where: { $0.prospectID == "db:42" }))
    }
}

import XCTest
@testable import WorkflowCore

@MainActor final class AutomaticClassificationTests: XCTestCase {
    private func prospect() -> Prospect {
        Prospect(id: "automatic-test", name: "Ana", phone: "5491155550000", verified: true, channel: .whatsapp, business: "Almacén", need: "Equipo", messages: [ChatMessage(text: "Me pasas q combos tenés? Tengo un almacén", incoming: true), ChatMessage(text: "Te paso la información para tu almacén", incoming: false)])
    }
    func testConsultationDoesNotInventInterestAndReplayIsIdempotent() throws {
        let core = try WorkflowEngine(storage: MemoryStorage())
        try core.addProspect(prospect())
        try core.classifyObservedConversations()
        XCTAssertEqual(try core.prospect("automatic-test").salesStage, .consultation)
        let before = core.workspace
        try core.classifyObservedConversations()
        XCTAssertEqual(core.workspace, before)
    }
    func testManualDecisionsAndAmbiguousRepliesArePreserved() {
        var p = prospect(); p.salesStage = .interested
        XCTAssertNil(AutomaticClassification.evaluate(p))
        p.salesStage = nil; p.messages.append(ChatMessage(text: "Me traen en estos días", incoming: true))
        XCTAssertNil(AutomaticClassification.evaluate(p))
        p.messages.append(ChatMessage(text: "Se me va de presupuesto", incoming: true))
        XCTAssertEqual(AutomaticClassification.evaluate(p)?.stage, .tooExpensive)
        p.messages.append(ChatMessage(text: "No es muy caro para mi", incoming: true))
        XCTAssertNil(AutomaticClassification.evaluate(p))
    }
    func testExactDatabasePlaceholderCanBeLinkedWithoutDuplicatingProspects() throws {
        let core = try WorkflowEngine(storage: MemoryStorage())
        let p = prospect(); try core.addProspect(p)
        try core.importDatabaseProspects([DatabaseProspect(id: 900, name: "Ana", phone: p.phone, business: "Almacén", stage: "Prospecto Nuevo")])
        try core.linkDatabase(p.id, databaseID: 900, expectedPhone: p.phone, name: "Ana", business: "Almacén")
        XCTAssertEqual(core.workspace.prospects.count, 1)
        XCTAssertEqual(try core.prospect(p.id).databaseProspectID, 900)
    }
    func testImportedPlaceholderIsRemovedOnlyWithoutLocalActivity() throws {
        let core = try WorkflowEngine(storage: MemoryStorage())
        let p = prospect()
        try core.importDatabaseProspects([DatabaseProspect(id: 900, name: "Ana", phone: p.phone, business: "Almacén", stage: "Prospecto Nuevo")])
        let input = InputConversation(id: "wa:test", name: "", phone: p.phone, channel: .whatsapp, account: "Ventas", messages: [InputMessage(id: "m1", text: "Info", incoming: true, date: Date())], sourceRevision: String(repeating: "a", count: 64), observedAt: Date())
        try core.synchronize(input)
        try core.linkDatabase("remote:wa:test", databaseID: 900, expectedPhone: p.phone, name: "Ana", business: "Almacén")
        XCTAssertEqual(core.workspace.prospects.count, 1)
        XCTAssertEqual(try core.prospect("remote:wa:test").databaseProspectID, 900)
    }
    func testUntouchedSuggestionsRefreshAndEditedTextIsPreserved() throws {
        let core = try WorkflowEngine(storage: MemoryStorage())
        let p = prospect(); try core.addProspect(p)
        try core.classify(p.id, stage: .consultation, reason: "Consulta")
        XCTAssertTrue(core.workspace.drafts[0].stale)
        try core.refreshUntouchedSuggestions()
        XCTAssertFalse(core.workspace.drafts[0].stale)
        let d = core.workspace.drafts[0]
        try core.edit(d.id, text: "Texto escrito por la persona")
        try core.classify(p.id, stage: .tooExpensive, reason: "Nueva evidencia registrada")
        try core.refreshUntouchedSuggestions()
        XCTAssertEqual(core.workspace.drafts[0].text, "Texto escrito por la persona")
        XCTAssertTrue(core.workspace.drafts[0].stale)
    }
    func testPlaceholderWithFollowUpIsNeverAbsorbed() throws {
        let core = try WorkflowEngine(storage: MemoryStorage())
        let p = prospect()
        try core.importDatabaseProspects([DatabaseProspect(id: 900, name: "Ana", phone: p.phone, business: "Almacén", stage: "Prospecto Nuevo")])
        try core.schedule("db:900", date: Date().addingTimeInterval(86400), note: "Acuerdo existente")
        let input = InputConversation(id: "wa:test", name: "", phone: p.phone, channel: .whatsapp, account: "Ventas", messages: [InputMessage(id: "m1", text: "Info", incoming: true, date: Date())], sourceRevision: String(repeating: "a", count: 64), observedAt: Date())
        try core.synchronize(input)
        XCTAssertThrowsError(try core.linkDatabase("remote:wa:test", databaseID: 900, expectedPhone: p.phone, name: "Ana", business: "Almacén"))
        XCTAssertEqual(core.workspace.prospects.count, 2)
    }
}

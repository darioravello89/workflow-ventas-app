import XCTest
@testable import WorkflowCore

@MainActor final class GreetingPolicyTests: XCTestCase {
    func testNamesArePersonalizedAndNumbersAndPlaceholdersAreNot() {
        XCTAssertEqual(GreetingPolicy.greeting(for: "Ana"), "Hola Ana!")
        XCTAssertEqual(GreetingPolicy.greeting(for: "  María José "), "Hola María José!")
        for name in ["", "+54 9 11 5555-0000", "5491155550000", "{telefono}", "Sin nombre", "Contacto"] {
            XCTAssertEqual(GreetingPolicy.greeting(for: name), "Hola!")
            let p = Prospect(id: "test", name: name, phone: "5491155550000", verified: true, channel: .whatsapp, business: "", need: "Info", messages: [])
            XCTAssertTrue(DraftGenerator.generate(for: p).text.hasPrefix("Hola!"))
        }
    }
    func testOldEditableDraftIsCorrectedAndPreviousReviewCannotBeUsed() throws {
        let storage = MemoryStorage()
        let e = try WorkflowEngine(storage: storage)
        let p = Prospect(id: "test", name: "Ana", phone: "5491155550000", verified: true, channel: .whatsapp, business: "", need: "Info", messages: [])
        try e.addProspect(p)
        let id = e.workspace.drafts[0].id
        try e.edit(id, text: "Hola +54 9 11 5555-0000! Cómo va?")
        XCTAssertEqual(try e.draft(id).text, "Hola! Cómo va?")
        storage.value.drafts[0].text = "Hola 5491155550000! Info"
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertEqual(try restarted.draft(id).text, "Hola! Info")
    }
    func testOldApprovedContentWithPhoneGreetingIsBlockedWithoutRewritingHistory() throws {
        let storage = MemoryStorage()
        let e = try WorkflowEngine(storage: storage)
        let p = Prospect(id: "test", name: "Ana", phone: "5491155550000", verified: true, channel: .whatsapp, business: "", need: "Info", messages: [])
        try e.addProspect(p)
        let r = try e.review(e.workspace.drafts[0].id)
        _ = try e.approveAssisted(r, check: SessionCheck(account: "Ventas", phone: p.phone, reviewedVersion: p.version))
        storage.value.operations[0].review.text = "Hola 5491155550000! Info"
        storage.value.drafts[0].text = "Hola 5491155550000! Info"
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertThrowsError(try restarted.approvedContent(r.id))
        XCTAssertEqual(restarted.workspace.operations[0].review.text, "Hola 5491155550000! Info")
    }
}

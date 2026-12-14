import XCTest
@testable import WorkflowCore

@MainActor final class BrowserSendTests: XCTestCase {
    private func setup(timeout: TimeInterval = 2) throws -> (URL, WorkflowEngine, BrowserSendBroker, BrowserSendTransport, Review, String, String) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("workflow-send-test-" + UUID().uuidString)
        let storage = try FileStorage(directory: root)
        let engine = try WorkflowEngine(storage: storage)
        let source = digest(Data("fixture-source".utf8)), instance = UUID().uuidString
        let input = InputConversation(id: "wa:fixture", name: "Ana", phone: "5491155550000", channel: .whatsapp, account: "Ventas", messages: [InputMessage(id: "m1", text: "Info", incoming: true, date: Date())], sourceRevision: source, observedAt: Date(), historyTruncated: true)
        try engine.synchronize(input)
        let binding: [String: Any] = ["profile":"Ventas", "instanceId":instance, "allowSending":true, "sendEnabledAt":Date().addingTimeInterval(-60).timeIntervalSince1970]
        try JSONSerialization.data(withJSONObject: binding).write(to: root.appendingPathComponent("browser-binding.json"))
        let broker = BrowserSendBroker(root: root)
        try broker.observe(instance: instance, phone: input.phone, sourceRevision: source)
        return (root, engine, broker, BrowserSendTransport(root: root, timeout: timeout), try engine.review(engine.workspace.drafts[0].id), instance, source)
    }
    private func waitForQueue(_ broker: BrowserSendBroker, _ id: UUID) async throws {
        for _ in 0..<100 {
            if FileManager.default.fileExists(atPath: broker.path(id,".pending.json").path) { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("No se guardó la intención de envío")
    }
    func testApprovedCommandIsClaimedOnceAndOnlyAConfirmedReceiptMarksSent() async throws {
        let (root,e,b,t,r,instance,source) = try setup(); defer { try? FileManager.default.removeItem(at: root) }
        let task = Task { try await e.sendApproved(r, explicitApproval: true, transport: t) }
        try await waitForQueue(b,r.id)
        let command = try XCTUnwrap(b.claim(instance: instance, phone: r.phone, sourceRevision: source))
        XCTAssertEqual(command.text, r.text)
        XCTAssertNil(try b.claim(instance: instance, phone: r.phone, sourceRevision: source))
        try b.record(BrowserSendReceipt(id:r.id,state:"sent",attempted:true,messageID:"fixture-outgoing",evidence:"Confirmado en fixture"), instance: instance)
        try await task.value
        XCTAssertEqual(e.workspace.operations.count, 1); XCTAssertEqual(e.workspace.operations[0].state, .sent)
    }
    func testNewNoContactDecisionCancelsAQueuedCommandBeforeAnyBrowserEffect() async throws {
        let (root,e,b,t,r,instance,source) = try setup(); defer { try? FileManager.default.removeItem(at: root) }
        let task = Task { try await e.sendApproved(r, explicitApproval: true, transport: t) }
        try await waitForQueue(b,r.id)
        try e.classify(r.prospectID, stage: .obsolete, reason: "Número de otra persona")
        XCTAssertNil(try b.claim(instance: instance, phone: r.phone, sourceRevision: source))
        try await task.value
        XCTAssertEqual(e.workspace.operations[0].state,.failed)
        XCTAssertEqual(b.receipt(r.id)?.attempted,false)
    }
    func testClaimedTimeoutBecomesUncertainAndIsNeverRedelivered() async throws {
        let (root,e,b,t,r,instance,source) = try setup(timeout:0.3); defer { try? FileManager.default.removeItem(at: root) }
        let task = Task { try await e.sendApproved(r, explicitApproval: true, transport: t) }
        try await waitForQueue(b,r.id)
        XCTAssertNotNil(try b.claim(instance: instance, phone: r.phone, sourceRevision: source))
        try await task.value
        XCTAssertEqual(e.workspace.operations[0].state,.uncertain)
        XCTAssertNil(try b.claim(instance: instance, phone: r.phone, sourceRevision: source))
        XCTAssertThrowsError(try e.regenerate(r.prospectID))
    }
    func testUnclaimedTimeoutIsCancelledWithoutSending() async throws {
        let (root,e,b,t,r,instance,source) = try setup(timeout:0.1); defer { try? FileManager.default.removeItem(at: root) }
        try await e.sendApproved(r, explicitApproval:true, transport:t)
        XCTAssertEqual(e.workspace.operations[0].state,.failed)
        XCTAssertNil(try b.claim(instance:instance,phone:r.phone,sourceRevision:source))
    }
    func testMobileApprovalIsPersistedAndSendsThroughTheSameOperationOnce() async throws {
        let (root,e,b,t,r,instance,source) = try setup(); defer { try? FileManager.default.removeItem(at:root) }
        let remote = try e.prepareRemoteReview(r.draftID,sendOnApproval:true)
        let receipt = RemoteReceipt(id:"fixture-question",revision:remote.review.revision,currentRevision:remote.review.revision,remoteHash:String(repeating:"a",count:64),localHash:remote.review.hash,state:"answered",answer:RemoteDecision(decision:"approve",comment:""),answeredAt:Date(),sourceId:remote.sourceID,sourceRevision:source,deliveryMode:"approved_browser")
        try e.recordRemoteReceipt(remote.id,receipt:receipt)
        let body = SalesPublishBody(remote,objective:"Relevar rubro")
        XCTAssertTrue(body.objective.hasPrefix("Al aprobar autorizás el envío"))
        XCTAssertEqual(e.workspace.operations[0].state,.awaitingManual)
        // The persisted approval is the durable queue; boot does not require the phone to approve again.
        let stored = try JSONDecoder().decode(Workspace.self,from:Data(contentsOf:root.appendingPathComponent("workspace.json")))
        XCTAssertEqual(stored.remoteReviews?.first?.sendOnApproval,true)
        let task = Task {try await e.sendPreviouslyApproved(remote.id,transport:t)}
        try await waitForQueue(b,remote.id)
        XCTAssertNotNil(try b.claim(instance:instance,phone:r.phone,sourceRevision:source))
        try b.record(BrowserSendReceipt(id:remote.id,state:"sent",attempted:true,messageID:"fixture-mobile-outgoing",evidence:"Fixture"),instance:instance)
        try await task.value
        do {try await e.sendPreviouslyApproved(remote.id,transport:t);XCTFail("Reenvió la aprobación")} catch {}
        XCTAssertEqual(e.workspace.operations.count,1)
    }
}

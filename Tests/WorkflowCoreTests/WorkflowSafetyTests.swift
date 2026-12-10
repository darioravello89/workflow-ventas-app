import XCTest
@testable import WorkflowCore

final class MemoryStorage: WorkspaceStorage {
    var value = Workspace()
    var fail = false
    func load() throws -> Workspace { value }
    func save(_ workspace: Workspace) throws { if fail { throw WorkflowError.blocked("Disk unavailable") }; value = workspace }
}
final class TestTransport: VerifiedTransport {
    var sends = 0
    var account = "Ventas"
    var phone = "5493415551234"
    var version = 1
    var result: TransportResult = .sent(evidence: "provider-message-123")
    var failure = false
    var suspend = false
    var continuation: CheckedContinuation<Void, Never>?
    func verify(review: Review) async throws -> SessionCheck { SessionCheck(account: account, phone: phone, reviewedVersion: version) }
    func send(review: Review, idempotencyKey: UUID) async throws -> TransportResult {
        sends += 1
        if suspend { await withCheckedContinuation { continuation = $0 } }
        if failure { throw URLError(.timedOut) }
        return result
    }
}
@MainActor final class WorkflowSafetyTests: XCTestCase {
    func setup() throws -> (WorkflowEngine, MemoryStorage, TestTransport, UUID) {
        let storage = MemoryStorage()
        let core = try WorkflowEngine(storage: storage)
        let prospect = Prospect(id: "test-contact", name: "Contacto ficticio", phone: "5493415551234", verified: true, channel: .whatsapp, business: "", need: "Ensayo", messages: [ChatMessage(text: "Quiero una demo", incoming: true)])
        try core.addProspect(prospect)
        return (core, storage, TestTransport(), core.workspace.drafts[0].id)
    }
    func testNoApprovalNeverCallsTransport() async throws {
        let (core, _, transport, id) = try setup()
        do { try await core.sendApproved(core.review(id), explicitApproval: false, transport: transport); XCTFail("Sent without approval") } catch {}
        XCTAssertEqual(transport.sends, 0); XCTAssertTrue(core.workspace.operations.isEmpty)
    }
    func testEditingTextOrAttachmentsInvalidatesDisplayedReview() async throws {
        let (core, _, transport, id) = try setup()
        let old = try core.review(id)
        try core.edit(id, text: "Texto cambiado")
        do { try await core.sendApproved(old, explicitApproval: true, transport: transport); XCTFail() } catch {}
        XCTAssertEqual(transport.sends, 0)
        let another = try core.review(id)
        try core.edit(id, sources: [Resource(title: "Fuente", url: "https://example.com", checkedAt: Date())])
        XCTAssertThrowsError(try core.approveAssisted(another, check: SessionCheck(account: "Ventas", phone: old.phone, reviewedVersion: 1)))
    }
    func testNewIncomingRequiresNewReview() throws {
        let (core, _, _, id) = try setup(); let old = try core.review(id)
        try core.incoming("test-contact", text: "Ya no necesito la demo")
        XCTAssertThrowsError(try core.review(id))
        XCTAssertThrowsError(try core.approveAssisted(old, check: SessionCheck(account: "Ventas", phone: old.phone, reviewedVersion: 1)))
        try core.regenerate("test-contact")
        XCTAssertEqual(try core.review(core.workspace.drafts.last!.id).conversationVersion, 2)
    }
    func testWrongAccountRecipientAndVersionBlocked() async throws {
        for kind in 0...2 {
            let (core, _, transport, id) = try setup()
            if kind == 0 { transport.account = "Tomas dario" }
            if kind == 1 { transport.phone = "5491111111111" }
            if kind == 2 { transport.version = 2 }
            do { try await core.sendApproved(core.review(id), explicitApproval: true, transport: transport); XCTFail() } catch {}
            XCTAssertEqual(transport.sends, 0)
        }
    }
    func testRecipientChangeInvalidatesReviewAndVerification() throws {
        let (core, _, _, id) = try setup(); let old = try core.review(id)
        try core.changeRecipient("test-contact", phone: "5491111111111", channel: .xportal)
        XCTAssertThrowsError(try core.approveAssisted(old, check: SessionCheck(account: "Ventas", phone: old.phone, reviewedVersion: 1)))
        XCTAssertFalse(try core.prospect("test-contact").verified)
    }
    func testDoubleClickAndRestartNeverResends() async throws {
        let (core, storage, transport, id) = try setup(); let r = try core.review(id)
        try await core.sendApproved(r, explicitApproval: true, transport: transport)
        do { try await core.sendApproved(r, explicitApproval: true, transport: transport); XCTFail() } catch {}
        let restarted = try WorkflowEngine(storage: storage)
        do { try await restarted.sendApproved(r, explicitApproval: true, transport: transport); XCTFail() } catch {}
        XCTAssertEqual(transport.sends, 1)
    }
    func testCrashDuringSendingRecoversAsUncertain() throws {
        let (core, storage, _, id) = try setup(); let r = try core.review(id)
        storage.value.operations.append(SendOperation(review: r, state: .sending))
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertEqual(restarted.workspace.operations[0].state, .uncertain)
        XCTAssertThrowsError(try restarted.review(id))
        XCTAssertThrowsError(try restarted.regenerate("test-contact"))
    }
    func testTimeoutNeverRetriesOrClaimsSuccess() async throws {
        let (core, storage, transport, id) = try setup(); transport.failure = true
        try await core.sendApproved(core.review(id), explicitApproval: true, transport: transport)
        XCTAssertEqual(core.workspace.operations[0].state, .uncertain)
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertThrowsError(try restarted.review(id))
        XCTAssertEqual(transport.sends, 1)
    }
    func testNoContactAndAgreedWaitingDate() throws {
        let (core, _, _, id) = try setup()
        try core.setDoNotContact("test-contact", value: true)
        XCTAssertThrowsError(try core.review(id))
        XCTAssertThrowsError(try core.schedule("test-contact", date: Date(), note: "No"))
        XCTAssertEqual(try core.prospect("test-contact").taskState, "Cancelado por no contactar")
    }
    func testSendSuccessRegistrationFailureOnlyRetriesRegistration() async throws {
        let (core, storage, transport, id) = try setup()
        let before = try core.prospect("test-contact").commercialState
        try await core.sendApproved(core.review(id), explicitApproval: true, transport: transport)
        let op = core.workspace.operations[0]
        XCTAssertEqual(op.state, .sent); XCTAssertTrue(op.registrationPending)
        storage.fail = true
        XCTAssertThrowsError(try core.confirmRegistration(op.id, evidence: "activity-1"))
        XCTAssertTrue(core.workspace.operations[0].registrationPending)
        storage.fail = false
        try core.confirmRegistration(op.id, evidence: "activity-1")
        XCTAssertFalse(core.workspace.operations[0].registrationPending)
        XCTAssertEqual(transport.sends, 1)
        XCTAssertEqual(try core.prospect("test-contact").commercialState, before)
        XCTAssertNil(try core.prospect("test-contact").nextFollowUp)
    }
    func testAssistedApprovalIsNotASendAndRequiresConfirmation() throws {
        let (core, storage, _, id) = try setup(); let r = try core.review(id)
        let op = try core.approveAssisted(r, check: SessionCheck(account: r.account, phone: r.phone, reviewedVersion: 1))
        XCTAssertEqual(core.workspace.operations[0].state, .awaitingManual)
        XCTAssertThrowsError(try core.confirmManual(op, evidence: "", account: r.account, phone: r.phone))
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertEqual(restarted.workspace.operations[0].state, .awaitingManual)
        try restarted.confirmManual(op, evidence: "Verificado en canal a las 12:00", account: r.account, phone: r.phone)
        XCTAssertEqual(restarted.workspace.operations[0].state, .sent)
        XCTAssertThrowsError(try restarted.confirmManual(op, evidence: "doble clic", account: r.account, phone: r.phone))
    }
    func testDiskFailurePreventsAnySend() async throws {
        let (core, storage, transport, id) = try setup(); let r = try core.review(id); storage.fail = true
        do { try await core.sendApproved(r, explicitApproval: true, transport: transport); XCTFail() } catch {}
        XCTAssertEqual(transport.sends, 0); XCTAssertTrue(core.workspace.operations.isEmpty)
    }
    func testAttachmentTamperingAndStaleClipboardBlocked() throws {
        let (core, _, _, id) = try setup()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("original".utf8).write(to: file)
        try core.edit(id, attachments: [Attachment(name: "test.txt", path: file.path, sha256: digest(Data("original".utf8)))])
        let r = try core.review(id)
        let op = try core.approveAssisted(r, check: SessionCheck(account: r.account, phone: r.phone, reviewedVersion: 1))
        try Data("changed".utf8).write(to: file)
        XCTAssertThrowsError(try core.approvedContent(op))
        try core.incoming("test-contact", text: "Mensaje nuevo")
        XCTAssertThrowsError(try core.approvedContent(op))
    }
    func testFilePersistenceExclusiveLockAndCorruptionFailClosed() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var storage: FileStorage? = try FileStorage(directory: folder)
        let core = try WorkflowEngine(storage: storage!, seed: true)
        XCTAssertThrowsError(try FileStorage(directory: folder))
        XCTAssertEqual(try storage!.load(), core.workspace)
        // Drop engine's reference by leaving a nested scope in separate test below.
        storage = nil
    }
    func testCorruptionIsNeverOverwrittenByDemoSeed() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = try FileStorage(directory: folder)
        let url = folder.appendingPathComponent("workspace.json")
        try Data("corrupt".utf8).write(to: url)
        XCTAssertThrowsError(try WorkflowEngine(storage: storage, seed: true))
        XCTAssertEqual(try String(contentsOf: url), "corrupt")
    }
    func testReprocessingDoesNotMoveFollowUp() throws {
        let (core, _, _, _) = try setup(); let date = Date().addingTimeInterval(86400)
        try core.schedule("test-contact", date: date, note: "Acuerdo")
        try core.regenerate("test-contact"); try core.regenerate("test-contact")
        XCTAssertEqual(try core.prospect("test-contact").nextFollowUp, date)
    }
    func testConcurrentDoubleClickSeesDurableIntent() async throws {
        let (core, _, transport, id) = try setup(); let r = try core.review(id)
        transport.suspend = true
        let first = Task { try await core.sendApproved(r, explicitApproval: true, transport: transport) }
        for _ in 0..<100 where transport.continuation == nil { await Task.yield() }
        XCTAssertNotNil(transport.continuation)
        do { try await core.sendApproved(r, explicitApproval: true, transport: transport); XCTFail("Duplicate in-flight dispatch") } catch {}
        transport.continuation?.resume(); try await first.value
        XCTAssertEqual(transport.sends, 1)
    }
    func testAgreedContactDateBlocksEarlyReviewAndFollowUp() throws {
        let (core, _, _, id) = try setup()
        let future = Date().addingTimeInterval(86400 * 3)
        try core.updateContext("test-contact", business: "Almacén", product: "Por confirmar", need: "Consulta", objections: "Esperar", commitments: "Contactar en tres días", notBefore: future)
        XCTAssertThrowsError(try core.review(id))
        try core.regenerate("test-contact")
        XCTAssertThrowsError(try core.review(core.workspace.drafts.last!.id))
        XCTAssertThrowsError(try core.schedule("test-contact", date: Date(), note: "Adelantado"))
        try core.schedule("test-contact", date: future, note: "Fecha acordada")
        XCTAssertEqual(try core.prospect("test-contact").nextFollowUp, future)
    }
    func testReconciliationOfAbsenceRequiresFreshApproval() throws {
        let (core, _, _, id) = try setup(); let r = try core.review(id)
        let op = try core.approveAssisted(r, check: SessionCheck(account: r.account, phone: r.phone, reviewedVersion: 1))
        try core.markUncertain(op)
        XCTAssertThrowsError(try core.confirmNotSent(op, evidence: ""))
        try core.confirmNotSent(op, evidence: "No está en el historial ni en mensajes pendientes del canal")
        XCTAssertThrowsError(try core.review(id))
        try core.regenerate("test-contact")
        let fresh = try core.review(core.workspace.drafts.last!.id)
        XCTAssertNotEqual(fresh.draftID, r.draftID)
        XCTAssertEqual(core.workspace.operations.count, 1)
    }
    func testDiskFailureAfterEffectRecoversWithoutSendingAgain() async throws {
        let (core, storage, transport, id) = try setup(); let r = try core.review(id)
        transport.suspend = true
        let job = Task { try await core.sendApproved(r, explicitApproval: true, transport: transport) }
        for _ in 0..<100 where transport.continuation == nil { await Task.yield() }
        XCTAssertNotNil(transport.continuation)
        storage.fail = true; transport.continuation?.resume()
        do { try await job.value; XCTFail() } catch {}
        storage.fail = false
        let restarted = try WorkflowEngine(storage: storage)
        XCTAssertEqual(restarted.workspace.operations[0].state, .uncertain)
        XCTAssertThrowsError(try restarted.review(id))
        XCTAssertEqual(transport.sends, 1)
    }
    func testAssistanceRequestDoesNotApproveAndChangedApproachInvalidatesReview() throws {
        let (core, storage, _, id) = try setup()
        let reviewed = try core.review(id)
        try core.requestAssistance(id, kind: "Solicitar skill", instruction: "Seleccionar PDF autorizado por rubro")
        XCTAssertTrue(core.workspace.operations.isEmpty)
        XCTAssertEqual(core.workspace.assistanceRequests?.count, 1)
        try core.requestAssistance(id, kind: "Cambiar enfoque", instruction: "Resolver la objeción antes de la demo", editedText: "Texto revisado")
        XCTAssertThrowsError(try core.approveAssisted(reviewed, check: SessionCheck(account: reviewed.account, phone: reviewed.phone, reviewedVersion: reviewed.conversationVersion)))
        XCTAssertEqual(try core.draft(id).text, "Texto revisado")
        XCTAssertEqual(try WorkflowEngine(storage: storage).workspace.assistanceRequests?.count, 2)
        XCTAssertTrue(core.workspace.operations.isEmpty)
    }
    func testDemoRulesAskBusinessFirstWithoutMakingUpMaterial() throws {
        let (core, _, _, id) = try setup(); let d = try core.draft(id)
        XCTAssertTrue(d.text.contains("qué negocio tenés")); XCTAssertTrue(d.sources.isEmpty); XCTAssertTrue(d.attachments.isEmpty)
        XCTAssertFalse(d.text.contains("horario"))
    }
}

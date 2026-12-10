import XCTest
@testable import WorkflowCore

@MainActor final class AutomaticSyncTests:XCTestCase {
    func input(revision:String=String(repeating:"a",count:64),phone:String="5493415551234",text:String="Quiero ver una demo") -> InputConversation {
        InputConversation(id:"portal:42",name:"Contacto de prueba",phone:phone,channel:.xportal,account:"vendedor",messages:[InputMessage(id:"1",text:text,incoming:true,date:Date(timeIntervalSince1970:1000))],sourceRevision:revision,observedAt:Date(),historyTruncated:false)
    }
    func setup()throws->WorkflowEngine {try WorkflowEngine(storage:MemoryStorage())}
    func receipt(_ r:RemoteReview,state:String="pending",decision:String?=nil,comment:String="") -> RemoteReceipt {
        RemoteReceipt(id:"remote-42",revision:r.review.revision,currentRevision:r.review.revision,remoteHash:String(repeating:"f",count:64),localHash:r.review.hash,state:state,answer:decision.map {RemoteDecision(decision:$0,comment:comment)},answeredAt:decision==nil ? nil : Date(),sourceId:r.sourceID,sourceRevision:r.sourceRevision)
    }
    func testAutomaticImportIsIdempotentAndPreservesCommercialStateAndTask()throws {
        let core=try setup();let value=input();try core.synchronize(value)
        let p=core.workspace.prospects[0];let date=Date().addingTimeInterval(86400)
        try core.schedule(p.id,date:date,note:"Acuerdo")
        try core.synchronize(value)
        XCTAssertEqual(core.workspace.prospects.count,1);XCTAssertEqual(core.workspace.prospects[0].version,1)
        XCTAssertEqual(core.workspace.prospects[0].nextFollowUp,date)
        XCTAssertEqual(core.workspace.prospects[0].commercialState,p.commercialState)
        XCTAssertEqual(core.workspace.drafts.count,1)
    }
    func testFreshIdenticalPollUpdatesObservationWithoutDuplicatingMessages()throws {
        let core=try setup();var v=input();v.observedAt=Date().addingTimeInterval(-200);try core.synchronize(v)
        XCTAssertThrowsError(try core.prepareRemoteReview(core.workspace.drafts[0].id))
        v.observedAt=Date();try core.synchronize(v)
        XCTAssertNoThrow(try core.prepareRemoteReview(core.workspace.drafts[0].id))
        XCTAssertEqual(core.workspace.prospects[0].messages.count,1)
    }
    func testNewMessageInvalidatesPublishedMobileReview()throws {
        let core=try setup();try core.synchronize(input());let r=try core.prepareRemoteReview(core.workspace.drafts[0].id)
        try core.recordRemoteReceipt(r.id,receipt:receipt(r))
        try core.synchronize(input(revision:String(repeating:"b",count:64),text:"Ahora necesito otra cosa"))
        XCTAssertFalse(core.remoteIsCurrent(r))
        XCTAssertThrowsError(try core.recordRemoteReceipt(r.id,receipt:receipt(r,state:"answered",decision:"approve")))
        XCTAssertTrue(core.workspace.operations.isEmpty)
    }
    func testRemoteApprovalCreatesOneManualOperationAndDoesNotSend()throws {
        let core=try setup();try core.synchronize(input());let r=try core.prepareRemoteReview(core.workspace.drafts[0].id)
        try core.recordRemoteReceipt(r.id,receipt:receipt(r))
        let approved=receipt(r,state:"answered",decision:"approve")
        try core.recordRemoteReceipt(r.id,receipt:approved);try core.recordRemoteReceipt(r.id,receipt:approved)
        XCTAssertEqual(core.workspace.operations.count,1);XCTAssertEqual(core.workspace.operations[0].state,.awaitingManual)
        XCTAssertFalse(core.workspace.operations[0].registrationPending)
    }
    func testRemoteRequestChangesNeverApproves()throws {
        let core=try setup();try core.synchronize(input());let r=try core.prepareRemoteReview(core.workspace.drafts[0].id)
        try core.recordRemoteReceipt(r.id,receipt:receipt(r,state:"answered",decision:"request_changes",comment:"Cambiar enfoque"))
        XCTAssertTrue(core.workspace.operations.isEmpty);XCTAssertEqual(core.workspace.remoteReviews?[0].state,"changes_requested")
        XCTAssertEqual(core.workspace.remoteReviews?[0].comment,"Cambiar enfoque")
    }
    func testMismatchedHashRevisionOriginOrReceiptDateCannotApprove()throws {
        for k in 0..<5 {
            let core=try setup();try core.synchronize(input());let r=try core.prepareRemoteReview(core.workspace.drafts[0].id)
            var response=receipt(r,state:"answered",decision:"approve")
            if k==0 {response.localHash="wrong"};if k==1 {response.currentRevision+=1};if k==2 {response.sourceId="portal:99"};if k==3 {response.sourceRevision="old"};if k==4 {response.answeredAt=nil}
            XCTAssertThrowsError(try core.recordRemoteReceipt(r.id,receipt:response));XCTAssertTrue(core.workspace.operations.isEmpty)
        }
    }
    func testEditingPublishedTextInvalidatesMobileReview()throws {
        let core=try setup();try core.synchronize(input());let r=try core.prepareRemoteReview(core.workspace.drafts[0].id)
        try core.edit(r.review.draftID,text:"Otro mensaje")
        XCTAssertThrowsError(try core.recordRemoteReceipt(r.id,receipt:receipt(r,state:"answered",decision:"approve")))
    }
    func testNoContactBlocksRemoteReviewEvenWithFreshSource()throws {
        let core=try setup();try core.synchronize(input());try core.setDoNotContact(core.workspace.prospects[0].id,value:true)
        XCTAssertThrowsError(try core.prepareRemoteReview(core.workspace.drafts[0].id))
        try core.synchronize(input(revision:String(repeating:"b",count:64)))
        XCTAssertTrue(core.workspace.prospects[0].doNotContact)
    }
    func testIdentityConflictAndDuplicateMessageIdsFailClosed()throws {
        let core=try setup();try core.synchronize(input())
        XCTAssertThrowsError(try core.synchronize(input(revision:String(repeating:"b",count:64),phone:"5491111111111")))
        var v=input(revision:String(repeating:"c",count:64));v.messages.append(v.messages[0])
        XCTAssertThrowsError(try core.synchronize(v));XCTAssertEqual(core.workspace.prospects[0].phone,"5493415551234")
    }
    func testRemoteReceiptPersistsAcrossRestartWithoutDuplicateApproval()throws {
        let storage=MemoryStorage();let core=try WorkflowEngine(storage:storage);try core.synchronize(input())
        let r=try core.prepareRemoteReview(core.workspace.drafts[0].id);try core.recordRemoteReceipt(r.id,receipt:receipt(r))
        let restarted=try WorkflowEngine(storage:storage)
        try restarted.recordRemoteReceipt(r.id,receipt:receipt(r,state:"answered",decision:"approve"))
        let again=try WorkflowEngine(storage:storage);XCTAssertEqual(again.workspace.operations[0].state,.awaitingManual)
    }
}

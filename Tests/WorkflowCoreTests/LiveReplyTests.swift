import XCTest
@testable import WorkflowCore

@MainActor final class LiveReplyTests:XCTestCase {
    private func input(_ revision:String,text:String="Info")->InputConversation {
        InputConversation(id:"wa:live-test",name:"Ana",phone:"5491155550033",channel:.whatsapp,account:"Ventas",messages:[InputMessage(id:"m1",text:text,incoming:true,date:Date())],sourceRevision:String(repeating:revision,count:64),observedAt:Date())
    }
    func testUserCanKeepEditedTextAfterNewMessagesWithoutReusingAnOldApproval() throws {
        let e=try WorkflowEngine(storage:MemoryStorage());try e.synchronize(input("a"))
        let d=e.workspace.drafts[0];try e.edit(d.id,text:"Mi respuesta personalizada")
        let reviewBefore=try e.review(d.id)
        try e.synchronize(input("b",text:"Tengo otra consulta"))
        XCTAssertThrowsError(try e.review(d.id));try e.keepEditedReply(d.id)
        let newReview=try e.review(d.id)
        XCTAssertEqual(newReview.text,"Mi respuesta personalizada")
        XCTAssertNotEqual(reviewBefore.hash,newReview.hash)
        XCTAssertThrowsError(try e.approveAssisted(reviewBefore,check:SessionCheck(account:"Ventas",phone:newReview.phone,reviewedVersion:reviewBefore.conversationVersion)))
    }
    func testKeepTextCannotModifyLockedOperationsOrUnverifiedRecipients() throws {
        let e=try WorkflowEngine(storage:MemoryStorage());try e.synchronize(input("a"))
        let d=e.workspace.drafts[0],r=try e.review(d.id)
        _=try e.approveAssisted(r,check:SessionCheck(account:"Ventas",phone:r.phone,reviewedVersion:r.conversationVersion))
        XCTAssertThrowsError(try e.keepEditedReply(d.id))
    }
    func testAlreadyAnsweredConversationDoesNotProposeAnImmediateDuplicateFollowUp() {
        let p=Prospect(id:"awaiting",name:"Ana",phone:"5491155550033",verified:true,channel:.whatsapp,business:"Comercio",need:"",messages:[ChatMessage(text:"Info",incoming:true),ChatMessage(text:"Te paso la información",incoming:false)])
        let d=DraftGenerator.generate(for:p)
        XCTAssertEqual(d.text,"");XCTAssertTrue(d.objective.contains("Ya respondiste"))
        var due=p;due.nextFollowUp=Date().addingTimeInterval(-60)
        XCTAssertFalse(DraftGenerator.generate(for:due).text.isEmpty)
    }
    func testAutomaticRefreshPreservesRequestedApproach() throws {
        let e=try WorkflowEngine(storage:MemoryStorage());try e.synchronize(input("a"))
        let id=e.workspace.prospects[0].id
        try e.regenerate(id,guidance:"Preguntar solo por el stock")
        try e.synchronize(input("b",text:"Tengo una ferretería"));try e.refreshUntouchedSuggestions()
        XCTAssertTrue(e.workspace.drafts.last!.objective.contains("Preguntar solo por el stock"))
    }
    func testSavedContactGuidanceSurvivesRegenerationWithoutApprovingOrSending() throws {
        let storage = MemoryStorage(), e = try WorkflowEngine(storage: storage)
        try e.synchronize(input("a"))
        let p = e.workspace.prospects[0], d = e.workspace.drafts[0]
        try e.requestAssistance(d.id, kind: "Indicaciones", instruction: "Primero confirmar cuántas sucursales tiene")
        try e.regenerate(p.id)
        let reloaded = try WorkflowEngine(storage: storage)
        XCTAssertEqual(reloaded.workspace.assistanceRequests?.last?.prospectID, p.id)
        XCTAssertTrue(reloaded.workspace.drafts.last!.objective.contains("cuántas sucursales"))
        XCTAssertEqual(reloaded.workspace.drafts.last!.state, .draft)
        XCTAssertTrue(reloaded.workspace.operations.isEmpty)
    }

}

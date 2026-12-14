import XCTest
@testable import WorkflowCore

final class ConversationInboxTests: XCTestCase {
    private func contact(_ id: String, incoming: Bool = true, date: Date = Date()) -> Prospect {
        Prospect(id: id, name: "Ana", phone: "5491155550000", verified: true, channel: .whatsapp, business: "Almacén", need: "Stock", messages: [ChatMessage(text: "Info", incoming: incoming, date: date)])
    }
    func testResponseStateChangesOnlyAfterOutgoingMessageAndReopensOnIncoming() {
        var p = contact("a")
        XCTAssertEqual(p.responseState, .unanswered)
        p.syncedAt = Date().addingTimeInterval(100)
        XCTAssertEqual(p.responseState, .unanswered)
        p.messages.append(ChatMessage(text: "Hola!", incoming: false, date: Date().addingTimeInterval(1)))
        XCTAssertEqual(p.responseState, .answered)
        p.messages.append(ChatMessage(text: "Tengo una duda", incoming: true, date: Date().addingTimeInterval(2)))
        XCTAssertEqual(p.responseState, .unanswered)
        p.messages.reverse()
        XCTAssertEqual(p.responseState, .unanswered)
    }
    func testUnansweredAndHistoryDoNotConfuseCRMRowsWithConversations() {
        let incoming = contact("a"), outgoing = contact("b", incoming: false)
        var crm = contact("c"); crm.messages = []
        var query = ConversationQuery()
        XCTAssertEqual(query.results(in: [outgoing,crm,incoming]).map(\.id), ["a"])
        query.unansweredOnly = false
        XCTAssertEqual(Set(query.results(in: [outgoing,crm,incoming]).map(\.id)), ["a","b"])
    }
    func testTagsCombineAnyOrAllAndIntersectSearchStagesAndResponseState() {
        var a = contact("a"); a.salesStage = .consultation; a.databaseTags = ["Almacenes", "Promoción"]
        var b = contact("b"); b.salesStage = .interested; b.databaseTags = ["Almacenes"]
        var query = ConversationQuery(); query.tags = ["Almacenes","Promoción"]
        XCTAssertEqual(query.results(in: [a,b]).count, 2)
        query.tagMatch = .all
        XCTAssertEqual(query.results(in: [a,b]).map(\.id), ["a"])
        query.salesStages = [.interested]
        XCTAssertTrue(query.results(in: [a,b]).isEmpty)
        query.salesStages = []; query.search = "almacen"; query.responseState = .answered
        XCTAssertTrue(query.results(in: [a,b]).isEmpty)
        query.responseState = .unanswered
        XCTAssertEqual(query.results(in: [a,b]).map(\.id), ["a"])
    }
    func testDateRangeIncludesEntireCordobaDayAndUsesMessageNotRefreshDate() {
        let iso = ISO8601DateFormatter()
        let day = iso.date(from: "2026-12-14T15:00:00Z")!
        let late = contact("late", date: iso.date(from:"2026-12-15T02:59:59Z")!)
        let next = contact("next", date: iso.date(from:"2026-12-15T03:00:00Z")!)
        var old = contact("old", date: iso.date(from:"2026-12-14T02:59:59Z")!); old.syncedAt = day
        var query = ConversationQuery(); query.from = day; query.through = day
        XCTAssertEqual(query.results(in: [old,next,late]).map(\.id), ["late"])
    }
    func testPagingClampsAfterFiltersAndTieSortIsStable() {
        let date = Date()
        let values = (0..<45).map { contact(String(format:"%03d",$0), date:date) }.reversed()
        let result = ConversationQuery().results(in: Array(values))
        XCTAssertEqual(result.first?.id,"000")
        let page = ConversationPage(total: result.count,size:20,index:2)
        XCTAssertEqual(page.label,"41–45 de 45"); XCTAssertEqual(result[page.range].count,5)
        XCTAssertEqual(ConversationPage(total:3,size:20,index:2).index,0)
        XCTAssertEqual(ConversationPage(total:0,size:20,index:7).label,"0 resultados")
    }
}

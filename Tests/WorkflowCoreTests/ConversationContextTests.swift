import XCTest
@testable import WorkflowCore

@MainActor final class ConversationContextTests: XCTestCase {
    private func handoff() -> Prospect {
        let entries: [(String,Bool)] = [
            ("Hola, quiero información",true),
            ("Qué negocio tenés?",false),
            ("Tengo un mini Market",true),
            ("Información https://xsoft-sistemas.com/productos/xportal",false),
            ("Podemos coordinar una llamada",true),
            ("Pasame el número de tu pareja y la llamo. Su nombre?",false),
            ("Elena",true),
            ("Tipo 17:30 la llamo",false),
            ("Ahí te habla me dijo",true)
        ]
        var p = Prospect(id:"context-fixture",name:"5491155550066",phone:"5491155550066",verified:true,channel:.whatsapp,business:"",need:"",messages:entries.enumerated().map { i,e in ChatMessage(text:e.0,incoming:e.1,date:Date(timeIntervalSince1970:100+Double(i))) })
        p.sourceID="wa:context-fixture"; p.sourceRevision=String(repeating:"a",count:64)
        return p
    }
    func testFullHistoryRecognizesMinimarketAndHandoffWithoutAssigningThirdPartyName() throws {
        let p=handoff(), context=ConversationContext(p)
        XCTAssertEqual(context.facts.business,"Minimarket"); XCTAssertNil(context.facts.name)
        XCTAssertTrue(context.hasCommercialInformation); XCTAssertTrue(context.hasCallContext); XCTAssertTrue(context.isHandoff)
        let text=try XCTUnwrap(context.summary()).text
        XCTAssertTrue(text.contains("Minimarket")); XCTAssertTrue(text.contains("otra persona")); XCTAssertTrue(text.contains("Pendiente confirmar"))
        XCTAssertFalse(text.contains("Se presentó como Elena")); XCTAssertFalse(text.contains("llamada realizada"))
        let draft=DraftGenerator.generate(for:p)
        XCTAssertEqual(draft.text,"Dale, gracias! Quedo atento a su mensaje.")
        XCTAssertFalse(draft.text.contains("qué negocio")); XCTAssertFalse(draft.text.contains("llamás"))
    }
    func testShortBusinessAnswerRequiresPreviousQuestionAndNegationIsNotInvented() {
        var p=handoff(); p.messages=[ChatMessage(text:"Qué negocio tenés?",incoming:false),ChatMessage(text:"Un kiosco",incoming:true)]
        XCTAssertEqual(ContactFacts(p).business,"Kiosco")
        p.messages=[ChatMessage(text:"Un kiosco",incoming:true)]; XCTAssertNil(ContactFacts(p).business)
        p.messages=[ChatMessage(text:"No tengo un mini market",incoming:true)]; XCTAssertNil(ContactFacts(p).business)
    }
    func testInitialDraftUsesKnownBusinessWithoutRepeatingBusinessQuestion() {
        var p=handoff(); p.messages=[ChatMessage(text:"Tengo un mini market",incoming:true)]
        let reply=DraftGenerator.generate(for:p).text
        XCTAssertTrue(reply.contains("Cómo te llamás")); XCTAssertFalse(reply.contains("qué negocio"))
        p.messages=[ChatMessage(text:"Me llamo Ana. Tengo un mini market",incoming:true)]
        XCTAssertFalse(DraftGenerator.generate(for:p).text.contains("Cómo te llamás"))
    }
    func testAdvancedAmbiguousConversationDoesNotProduceGenericDataCollection() {
        var p=handoff(); p.messages.removeLast(); p.messages.append(ChatMessage(text:"Me traen en estos días",incoming:true))
        let reply=DraftGenerator.generate(for:p)
        XCTAssertEqual(reply.text,""); XCTAssertTrue(reply.objective.contains("contexto previo"))
    }
    func testNoAudioInterpretationOrConfirmedCallIsInvented() throws {
        var p=handoff(); p.messages.append(ChatMessage(text:"[Mensaje sin texto: revisar audio o archivo en WhatsApp]",incoming:true))
        let summary=try XCTUnwrap(ConversationContext(p).summary())
        XCTAssertTrue(summary.text.contains("su contenido no se interpretó"))
        XCTAssertEqual(DraftGenerator.generate(for:p).text,"")
    }
    func testSummarySurvivesRestartAndRefreshDoesNotCreateEventsOnReadOnlyPolling() throws {
        let storage=MemoryStorage(), e=try WorkflowEngine(storage:storage), p=handoff()
        try e.addProspect(p); try e.enrichObservedContacts(); try e.refreshConversationSummaries()
        let first=try XCTUnwrap(e.prospect(p.id).conversationSummary), count=e.workspace.audit.count
        try e.refreshConversationSummaries(); XCTAssertEqual(e.workspace.audit.count,count)
        XCTAssertEqual(try e.prospect(p.id).conversationSummary?.eventID,first.eventID)
        let loaded=try WorkflowEngine(storage:storage)
        XCTAssertEqual(try loaded.prospect(p.id).conversationSummary,first)
        try loaded.editConversationSummary(p.id,text:"Confirmar si se concretó el contacto con la otra persona.")
        try loaded.incoming(p.id,text:"Tengo otra consulta"); try loaded.refreshConversationSummaries()
        XCTAssertEqual(try loaded.prospect(p.id).conversationSummary?.origin,.operatorEdited)
        XCTAssertNotEqual(try loaded.prospect(p.id).conversationSummary?.sourceFingerprint,ConversationContext(try loaded.prospect(p.id)).fingerprint)
    }
    func testSameStateWithANewMessageKeepsTheSameNotesEvent() throws {
        let e=try WorkflowEngine(storage:MemoryStorage()), p=handoff()
        try e.addProspect(p); try e.refreshConversationSummaries()
        let first=try XCTUnwrap(e.prospect(p.id).conversationSummary)
        try e.incoming(p.id,text:"Ahí te habla me dijo"); try e.refreshConversationSummaries()
        let checked=try XCTUnwrap(e.prospect(p.id).conversationSummary)
        XCTAssertEqual(checked.eventID,first.eventID); XCTAssertEqual(checked.notesBlock,first.notesBlock)
        XCTAssertEqual(checked.checkedFingerprint,ConversationContext(try e.prospect(p.id)).fingerprint)
    }
    func testNotesParserUsesLatestBlockAndDoesNotTreatOrdinaryNotesAsSummary() throws {
        let first=try XCTUnwrap(ConversationContext(handoff()).summary())
        let next=ConversationSummary(text:"Nueva situación revisada",sourceFingerprint:first.sourceFingerprint,origin:.operatorEdited)
        let parsed=try XCTUnwrap(ConversationSummary.latest(in:"Nota humana\n"+next.notesBlock+"\n"+first.notesBlock))
        XCTAssertEqual(parsed.text,next.text); XCTAssertEqual(parsed.eventID,next.eventID)
        XCTAssertNil(ConversationSummary.latest(in:"Este prospecto pidió información."))
    }
    func testDisplayPrefersNameThenBusinessAndOnlyUsesRealDatabaseIDSeparately() {
        var p=handoff(); XCTAssertEqual(p.displayTitle,p.phone)
        p.business="Minimarket"; XCTAssertEqual(p.displayTitle,"Minimarket")
        p.businessName="Comercio de ejemplo"; XCTAssertEqual(p.displayTitle,"Comercio de ejemplo")
        p.name="Ana"; XCTAssertEqual(p.displayTitle,"Ana")
        XCTAssertNil(p.databaseProspectID)
        p.databaseProspectID=1234; XCTAssertEqual(p.databaseProspectID,1234)
    }
    func testLegacyBadDataCollectionTemplateRefreshesButEditedReplyStays() throws {
        let p=handoff(); var w=Workspace(); w.prospects=[p]
        var d=Draft(prospectID:p.id,text:"Hola! Cómo te llamás y qué negocio tenés? Así te paso la información que te sirva.",objective:"Relevar solamente los datos mínimos que faltan para registrar el prospecto.",conversationVersion:p.version)
        d.revision=2; w.drafts=[d]
        let storage=MemoryStorage(); try storage.save(w)
        let e=try WorkflowEngine(storage:storage)
        try e.enrichObservedContacts(); try e.refreshConversationSummaries(); try e.refreshUntouchedSuggestions()
        XCTAssertEqual(e.workspace.drafts[0].text,"Dale, gracias! Quedo atento a su mensaje.")
        try e.edit(e.workspace.drafts[0].id,text:"Mi respuesta editada")
        try e.incoming(p.id,text:"Otra novedad"); try e.refreshUntouchedSuggestions()
        XCTAssertEqual(e.workspace.drafts[0].text,"Mi respuesta editada")
    }
}

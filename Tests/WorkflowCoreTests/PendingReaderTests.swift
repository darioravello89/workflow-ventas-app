import XCTest
@testable import WorkflowCore

@MainActor final class PendingReaderTests:XCTestCase {
    private func contact(_ texts:[String])->Prospect {
        var p=Prospect(id:"reader-test",name:"5491155550100",phone:"5491155550100",verified:true,channel:.whatsapp,business:"",need:"",messages:texts.map{ChatMessage(text:$0,incoming:true)})
        p.sourceID="wa:synthetic";p.sourceRevision=String(repeating:"a",count:64);return p
    }
    func testMinimumFieldsRequireExplicitSelfReportedDataAndRealCatalog() {
        let p=contact(["Me llamo Elena Perez. Tengo un kiosco"]),facts=ContactFacts(p)
        XCTAssertEqual(facts.name,"Elena Perez");XCTAssertEqual(facts.business,"Kiosco")
        XCTAssertEqual(facts.businessID(in:[DatabaseBusiness(id:77,name:"Comercio")]),77)
        XCTAssertNil(facts.businessID(in:[DatabaseBusiness(id:22,name:"Restaurante")]))
        XCTAssertNil(ContactFacts(contact(["Soy cliente del sistema"])).name)
        XCTAssertNil(ContactFacts(contact(["No tengo un kiosco"])).business)
    }
    func testEnrichmentPreservesExistingIdentityAndDoesNotWriteDemoFacts() throws {
        let e=try WorkflowEngine(storage:MemoryStorage())
        var p=contact(["Me llamo Elena. Tengo un kiosco"]);p.name="Nombre confirmado"
        try e.addProspect(p);try e.enrichObservedContacts()
        let actual=try e.prospect(p.id);XCTAssertEqual(actual.name,"Nombre confirmado");XCTAssertEqual(actual.business,"Kiosco")
    }
    func testAutomaticStatesCanAdvanceWithNewEvidenceButManualStateIsPreserved() throws {
        let e=try WorkflowEngine(storage:MemoryStorage());var p=contact(["Quisiera más información"])
        try e.addProspect(p);try e.classifyObservedConversations()
        XCTAssertEqual(try e.prospect(p.id).salesStage,.consultation)
        XCTAssertEqual(try e.prospect(p.id).salesStageAutomatic,true)
        let messages=[InputMessage(id:"m1",text:"Quisiera más información",incoming:true,date:Date(timeIntervalSince1970:100)),InputMessage(id:"m2",text:"Información para tu comercio",incoming:false,date:Date(timeIntervalSince1970:200)),InputMessage(id:"m3",text:"Se me va de presupuesto",incoming:true,date:Date(timeIntervalSince1970:300))]
        let input=InputConversation(id:"synthetic",name:"",phone:p.phone,channel:.whatsapp,account:"Ventas",messages:messages,sourceRevision:String(repeating:"b",count:64),observedAt:Date())
        try e.synchronize(input);let remote="remote:synthetic"
        try e.classify(remote,stage:.consultation,reason:"Consulta automática inicial",automatic:true)
        // A fresh revision carries the explicit price objection.
        var fresh=input;fresh.sourceRevision=String(repeating:"c",count:64);try e.synchronize(fresh)
        try e.classifyObservedConversations();XCTAssertEqual(try e.prospect(remote).salesStage,.tooExpensive)
        try e.classify(remote,stage:.doubtful,reason:"Decisión del usuario")
        fresh.sourceRevision=String(repeating:"d",count:64);try e.synchronize(fresh);try e.classifyObservedConversations()
        XCTAssertEqual(try e.prospect(remote).salesStage,.doubtful)
    }
    func testInterestRequiresNeedAndEarlierResponseAndWrongRecipientStopsContact() throws {
        var p=contact(["Me interesa"]);XCTAssertNil(AutomaticClassification.evaluate(p))
        p.messages=[ChatMessage(text:"Necesito controlar el stock",incoming:true,date:Date(timeIntervalSince1970:100)),ChatMessage(text:"Te paso la propuesta",incoming:false,date:Date(timeIntervalSince1970:200)),ChatMessage(text:"Me interesa",incoming:true,date:Date(timeIntervalSince1970:300))]
        XCTAssertEqual(AutomaticClassification.evaluate(p)?.stage,.interested)
        p.messages.append(ChatMessage(text:"Es un número equivocado",incoming:true))
        XCTAssertEqual(AutomaticClassification.evaluate(p)?.stage,.obsolete)
        let e=try WorkflowEngine(storage:MemoryStorage());try e.addProspect(p);try e.classifyObservedConversations()
        XCTAssertTrue(try e.prospect(p.id).contactSuppressed)
    }
    func testIncompleteContactsGetDataCollectionDraftWithoutPhoneGreeting() {
        let p=contact(["Hola, info"]),d=DraftGenerator.generate(for:p)
        XCTAssertTrue(d.text.contains("Cómo te llamás"));XCTAssertFalse(d.text.contains(p.phone))
        var named=p;named.name="Elena";let reply=DraftGenerator.generate(for:named)
        XCTAssertTrue(reply.text.hasPrefix("Hola Elena!"));XCTAssertFalse(reply.text.contains("\\(greeting)"))
    }
    func testMediaIsPendingAndNeverBecomesAnInventedCommercialReply() {
        let p=contact(["[Mensaje sin texto: revisar audio o archivo en WhatsApp]"])
        XCTAssertNil(AutomaticClassification.evaluate(p));XCTAssertEqual(DraftGenerator.generate(for:p).text,"")
    }
    func testClosedSaleNeedsDatabaseConfirmationAndWaitingNeedsDate() {
        var p=contact(["Ya pagué"]);XCTAssertNil(AutomaticClassification.evaluate(p))
        p.commercialState="Cierre realizado";XCTAssertEqual(AutomaticClassification.evaluate(p)?.stage,.customer)
        p.commercialState="Prospecto Nuevo";p.messages=[ChatMessage(text:"Quiero comprar cuando abra, estoy esperando la apertura",incoming:true)]
        XCTAssertNil(AutomaticClassification.evaluate(p));p.nextFollowUp=Date().addingTimeInterval(86400)
        XCTAssertEqual(AutomaticClassification.evaluate(p)?.stage,.waiting)
    }
    func testOldUntouchedTemplateRefreshesAfterMigrationButHumanTextStays() throws {
        var p=contact(["Hola, info"])
        let text="Hola! Retomo lo que nos contaste. Querés que revisemos juntos el próximo paso?"
        var d=Draft(prospectID:p.id,text:text,objective:"Retomar la necesidad registrada sin repetir preguntas sobre datos ya recibidos.",conversationVersion:p.version)
        d.revision=2;d.stale=true
        var w=Workspace();w.prospects=[p];w.drafts=[d]
        let storage=MemoryStorage();try storage.save(w)
        let e=try WorkflowEngine(storage:storage);try e.refreshUntouchedSuggestions()
        XCTAssertTrue(e.workspace.drafts[0].text.contains("Cómo te llamás"));XCTAssertFalse(e.workspace.drafts[0].stale)
        let edited=e.workspace.drafts[0];try e.edit(edited.id,text:"Mi respuesta personalizada")
        try e.classify(p.id,stage:.consultation,reason:"Evidencia nueva");try e.refreshUntouchedSuggestions()
        XCTAssertEqual(e.workspace.drafts[0].text,"Mi respuesta personalizada")
    }
}

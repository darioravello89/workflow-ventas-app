import Foundation

/// Conservative classification from observed incoming text. Unknown cases stay unchanged.
public enum AutomaticClassification {
    public struct Decision { public var stage: SalesStage; public var reason: String }
    public static func evaluate(_ p: Prospect) -> Decision? {
        let legacyAutomatic=p.salesStageAutomatic==nil && p.salesStageReason?.hasPrefix("Clasificación automática:")==true
        guard !p.demo, p.verified, !p.contactSuppressed,
              (p.salesStage == nil || p.salesStageAutomatic == true || legacyAutomatic), !p.messages.isEmpty else { return nil }
        if p.salesStageAutomatic == true, let source=p.sourceRevision,source==p.salesStageSourceRevision,
           !(p.commercialState=="Cierre realizado"&&p.salesStage != .customer){return nil}
        let incoming = p.messages.filter(\.incoming)
        guard let last = incoming.last else { return nil }
        if last.text.hasPrefix("[Mensaje sin texto:"){return nil}
        let text = last.text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_AR"))
        let all = incoming.map(\.text).joined(separator: " ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_AR"))
        if p.commercialState.compare("Cierre realizado",options:[.caseInsensitive,.diacriticInsensitive]) == .orderedSame {
            return Decision(stage:.customer,reason:"Clasificación automática: cierre realizado confirmado en la ficha de XPortal.")
        }
        guard !["no es muy caro", "no se me va de presupuesto", "ya pague", "ya compre", "ya soy cliente", "no me interesa", "no me escribas", "no me contacten"].contains(where: text.contains) else { return nil }
        if ["numero equivocado", "no conozco a esa persona", "este numero ya no es de"].contains(where:text.contains),!text.contains("no es un numero equivocado") {
            return Decision(stage:.obsolete,reason:"Clasificación automática: el último mensaje confirma un destinatario equivocado. No contactar.")
        }
        if ["me resulta muy caro", "es muy caro para mi", "se me va de presupuesto", "no puedo pagar ese precio"].contains(where: text.contains) {
            return Decision(stage: .tooExpensive, reason: "Clasificación automática: objeción explícita de precio en el último mensaje recibido.")
        }
        if ["consultarlo con mi socio", "consultar con mi socio", "hablarlo con mi pareja", "consultarlo con mi marido"].contains(where: text.contains) {
            return Decision(stage: .doubtful, reason: "Clasificación automática: el contacto indicó que debe consultar la decisión con otra persona.")
        }
        // A question or a sent PDF does not prove interest, purchase, blocking or rejection.
        if let followUp=p.nextFollowUp,followUp>Date(),p.notBefore == nil || followUp>=p.notBefore!,
           ["quiero comprar", "voy a comprar", "lo compro"].contains(where:text.contains),
           ["cuando abra", "cuando abramos", "esperando", "apertura"].contains(where:text.contains) {
            return Decision(stage:.waiting,reason:"Clasificación automática: intención de compra y espera explícita, con fecha de seguimiento ya registrada.")
        }
        let explicitInterest=["me interesa", "quiero comprar", "quiero contratar"].contains(where:text.contains)
        let hasNeed=["stock", "inventario", "ventas", "caja", "pedidos", "facturacion"].contains(where:all.contains)
        if explicitInterest&&hasNeed&&p.messages.contains(where:{!$0.incoming&&$0.date<last.date}) {
            return Decision(stage:.interested,reason:"Clasificación automática: el contacto expresó interés y una necesidad concreta después de recibir una respuesta comercial.")
        }
        if explicitInterest{return nil}
        if p.salesStage == .noReply,p.messages.last?.incoming == true,!p.business.isEmpty,GreetingPolicy.greeting(for:p.name) != "Hola!" {
            return Decision(stage:.consultation,reason:"Clasificación automática: el contacto completó los datos mínimos y retomó la consulta.")
        }
        let lastOutgoing=p.messages.last(where:{!$0.incoming})?.text.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"es_AR")) ?? ""
        if ["todavia no tenemos", "aun no contamos", "no esta disponible todavia"].contains(where:lastOutgoing.contains),
           ["necesito", "integracion", "modulo", "funcionalidad"].contains(where:text.contains) {
            return Decision(stage:.pendingFeature,reason:"Clasificación automática: la conversación documenta una necesidad y una respuesta que confirma que aún no está disponible.")
        }
        let asks = ["mas informacion", "mas info", "me pasas", "quisiera informacion", "que combos", "q combos", "venden todo el combo"]
        if asks.contains(where: all.contains), p.messages.last?.incoming == false {
            return Decision(stage: .consultation, reason: "Clasificación automática: consulta recibida y respuesta comercial enviada; no hay una respuesta posterior del contacto en la conversación observada.")
        }
        if asks.contains(where:text.contains),incoming.count<=2 {
            return Decision(stage:.consultation,reason:"Clasificación automática: consulta de información recibida; pendiente de respuesta comercial.")
        }
        if let final=p.messages.last,!final.incoming,Date().timeIntervalSince(final.date)>48*3600,
           (p.business.isEmpty || GreetingPolicy.greeting(for:p.name)=="Hola!"),
           ["como te llamas", "que negocio tenes", "tu nombre", "que rubro"].contains(where:lastOutgoing.contains) {
            return Decision(stage:.noReply,reason:"Clasificación automática: se solicitaron datos mínimos y no hay respuesta posterior observada durante más de 48 horas.")
        }
        return nil
    }
}

extension WorkflowEngine {
    public func classifyObservedConversations() throws {
        for p in workspace.prospects {
            if let decision = AutomaticClassification.evaluate(p) {
                try classify(p.id, stage: decision.stage, reason: decision.reason, automatic:true)
            }
        }
    }
    public func refreshUntouchedSuggestions() throws {
        for p in workspace.prospects where !p.demo && !p.contactSuppressed {
            let drafts = workspace.drafts.filter { $0.prospectID == p.id }
            let legacyText="\(GreetingPolicy.greeting(for:p.name)) Retomo lo que nos contaste. Querés que revisemos juntos el próximo paso?"
            let legacyTemplate=drafts.last.map{$0.text==legacyText && $0.objective.hasPrefix("Retomar la necesidad registrada sin repetir preguntas")} ?? false
            let oldMinimumTemplates = ["Hola! Cómo te llamás y qué negocio tenés? Así te paso la información que te sirva.", "Hola! Cómo te llamás? Así te paso la información para tu negocio."]
            let oldMinimumTemplate = drafts.last.map { oldMinimumTemplates.contains($0.text) && $0.objective == "Relevar solamente los datos mínimos que faltan para registrar el prospecto." } ?? false

            guard let d = drafts.last, drafts.count == 1,
                  d.state == .draft, (d.revision == 1 || legacyTemplate || oldMinimumTemplate), d.attachments.isEmpty, d.sources.isEmpty,
                  !workspace.operations.contains(where: { $0.review.prospectID == p.id }) else { continue }
            let marker="Indicación para tu edición: "
            let guidance=d.objective.contains(marker) ? String(d.objective.components(separatedBy:marker).last ?? "") : ""
            let fresh=DraftGenerator.generate(for:p,guidance:guidance)
            guard d.stale || d.text != fresh.text else{continue}
            try regenerate(p.id,guidance:guidance)
        }
    }
}

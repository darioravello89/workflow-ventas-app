import Foundation

/// Conservative classification from observed incoming text. Unknown cases stay unchanged.
public enum AutomaticClassification {
    public struct Decision { public var stage: SalesStage; public var reason: String }
    public static func evaluate(_ p: Prospect) -> Decision? {
        guard !p.demo, p.verified, !p.contactSuppressed,
              p.salesStage == nil, !p.messages.isEmpty else { return nil }
        let incoming = p.messages.filter(\.incoming)
        guard let last = incoming.last else { return nil }
        let text = last.text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_AR"))
        let all = incoming.map(\.text).joined(separator: " ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_AR"))
        guard !p.commercialState.localizedCaseInsensitiveContains("Cierre realizado"),
              !["no es muy caro", "no se me va de presupuesto", "ya pague", "ya compre", "ya soy cliente", "no me interesa", "no me escribas", "no me contacten", "me interesa", "quiero comprar", "quiero contratar"].contains(where: all.contains) else { return nil }
        if ["me resulta muy caro", "es muy caro para mi", "se me va de presupuesto", "no puedo pagar ese precio"].contains(where: text.contains) {
            return Decision(stage: .tooExpensive, reason: "Clasificación automática: objeción explícita de precio en el último mensaje recibido.")
        }
        if ["consultarlo con mi socio", "consultar con mi socio", "hablarlo con mi pareja", "consultarlo con mi marido"].contains(where: text.contains) {
            return Decision(stage: .doubtful, reason: "Clasificación automática: el contacto indicó que debe consultar la decisión con otra persona.")
        }
        // A question or a sent PDF does not prove interest, purchase, blocking or rejection.
        let asks = ["mas informacion", "mas info", "me pasas", "quisiera informacion", "que combos", "q combos", "venden todo el combo"]
        if asks.contains(where: all.contains), p.messages.last?.incoming == false {
            return Decision(stage: .consultation, reason: "Clasificación automática: consulta recibida y respuesta comercial enviada; no hay una respuesta posterior del contacto en la conversación observada.")
        }
        return nil
    }
}

extension WorkflowEngine {
    public func classifyObservedConversations() throws {
        for p in workspace.prospects {
            if let decision = AutomaticClassification.evaluate(p) {
                try classify(p.id, stage: decision.stage, reason: decision.reason)
            }
        }
    }
    public func refreshUntouchedSuggestions() throws {
        for p in workspace.prospects where !p.demo && !p.contactSuppressed {
            let drafts = workspace.drafts.filter { $0.prospectID == p.id }
            guard let d = drafts.last, drafts.count == 1, d.stale,
                  d.state == .draft, d.revision == 1, d.attachments.isEmpty, d.sources.isEmpty,
                  !workspace.operations.contains(where: { $0.review.prospectID == p.id }) else { continue }
            try regenerate(p.id)
        }
    }
}

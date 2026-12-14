import Foundation

public struct ConversationSummary: Codable, Equatable {
    public enum Origin: String, Codable { case localRules, operatorEdited }
    public var eventID: UUID
    public var text: String
    public var sourceFingerprint: String
    public var checkedFingerprint: String?
    public var origin: Origin
    public var updatedAt: Date
    public init(text: String, sourceFingerprint: String, origin: Origin = .localRules, eventID: UUID = UUID(), updatedAt: Date = Date()) {
        self.eventID = eventID; self.text = text; self.sourceFingerprint = sourceFingerprint; self.origin = origin; self.updatedAt = updatedAt
    }
    public var notesBlock: String {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let at = formatter.string(from: updatedAt)
        return "[workflow-sales-summary:\(eventID.uuidString.lowercased());source:\(sourceFingerprint);origin:\(origin.rawValue);at:\(at)]\nResumen de estado · \(origin == .localRules ? "contexto local" : "revisado por operador")\n\(text)\n[/workflow-sales-summary]"
    }
    public static func latest(in notes: String) -> ConversationSummary? {
        let pattern = #"\[workflow-sales-summary:([0-9a-fA-F-]{36});source:([0-9a-f]{64});origin:(localRules|operatorEdited);at:([^\]\r\n]+)\]\r?\nResumen de estado[^\r\n]*\r?\n(.*?)\r?\n\[/workflow-sales-summary\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators),
              let match = regex.firstMatch(in: notes, range: NSRange(notes.startIndex..., in: notes)) else { return nil }
        func part(_ n: Int) -> String { Range(match.range(at: n), in: notes).map { String(notes[$0]) } ?? "" }
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let event = UUID(uuidString: part(1)), let origin = Origin(rawValue: part(3)),
              let date = formatter.date(from: part(4)) ?? ISO8601DateFormatter().date(from: part(4)), !part(5).isEmpty, part(5).count <= 2000 else { return nil }
        return ConversationSummary(text: part(5), sourceFingerprint: part(2), origin: origin, eventID: event, updatedAt: date)
    }
}
public extension Prospect {
    var hasKnownContactName: Bool { GreetingPolicy.greeting(for: name) != "Hola!" }
    var displayTitle: String {
        if hasKnownContactName { return name.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let businessName, !businessName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return businessName }
        if !business.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return business }
        return phone.isEmpty ? "Contacto sin identificar" : phone
    }
}
/// Conservative local context from the observed history. No AI or audio interpretation.
public struct ConversationContext {
    public let prospect: Prospect
    public let messages: [ChatMessage]
    public let facts: ContactFacts
    public init(_ prospect: Prospect) {
        self.prospect = prospect; facts = ContactFacts(prospect)
        messages = prospect.messages.enumerated().sorted { a,b in a.element.date == b.element.date ? a.offset < b.offset : a.element.date < b.element.date }.map(\.element)
    }
    public static func normalized(_ text: String) -> String { text.folding(options: [.caseInsensitive,.diacriticInsensitive], locale: Locale(identifier: "es_AR")) }
    public var lastIncoming: String { Self.normalized(messages.last(where: \.incoming)?.text ?? "") }
    public var business: String { prospect.business.isEmpty ? facts.business ?? "" : prospect.business }
    public var hasPreviousResponse: Bool { messages.contains { !$0.incoming } }
    public var hasCommercialInformation: Bool {
        messages.contains { !$0.incoming && ["https://xsoft-sistemas.com/", "tenemos soporte", "alertas de stock", "funciona sin internet"].contains(where: Self.normalized($0.text).contains) }
    }
    public var hasCallContext: Bool {
        messages.contains { m in let t = Self.normalized(m.text); return ["llamada", "llamado", "la llamo", "lo llamo", "llamar", "te llamo"].contains(where: t.contains) }
    }
    public var isHandoff: Bool {
        guard messages.last?.incoming == true else { return false }
        return ["ahi te habla", "te va a hablar", "te habla me dijo", "ahi te escribe", "ella te escribe", "el te escribe", "se va a comunicar", "se comunica con vos", "te va a escribir"].contains(where: lastIncoming.contains)
    }
    public var isCallRequest: Bool {
        messages.last?.incoming == true && ["coordinar el llamado", "coordinar la llamada", "podemos hablar por telefono", "me podes llamar", "podes llamarme", "cuando me llamas"].contains(where: lastIncoming.contains)
    }
    public var isInitialInquiry: Bool {
        messages.filter(\.incoming).count <= 2 && !hasCommercialInformation && !hasCallContext && !isHandoff
    }
    public var fingerprint: String {
        let parts = messages.map { "\($0.externalID ?? $0.id.uuidString)|\($0.incoming)|\($0.date.timeIntervalSince1970)|\($0.text)" }
        return digest(Data(([prospect.name, prospect.businessName ?? "", business, prospect.commercialState, prospect.salesStage?.rawValue ?? "", prospect.nextFollowUp.map { String($0.timeIntervalSince1970) } ?? ""] + parts).joined(separator: "\u{001f}").utf8))
    }
    public func summary() -> ConversationSummary? {
        guard !messages.isEmpty else { return nil }
        var lines: [String] = []
        if let reported = facts.business { lines.append("Negocio informado: \(reported).") }
        else if !business.isEmpty { lines.append("Rubro registrado: \(business).") }
        if let name = facts.name { lines.append("Se presentó como \(name).") }
        if hasCommercialInformation { lines.append("Se compartió información comercial en la conversación.") }
        if prospect.contactSuppressed {
            lines.append("Contacto bloqueado para nuevos mensajes: \(prospect.salesStage?.title ?? "No contactar").")
        } else if messages.last?.text.hasPrefix("[Mensaje sin texto:") == true {
            lines.append("Hay un audio o archivo pendiente de revisar; su contenido no se interpretó.")
        } else if isHandoff {
            lines.append(hasCallContext ? "Se coordinó una llamada con otra persona." : "El último intercambio deriva el contacto a otra persona.")
            lines.append("El contacto indicó que esa persona se comunicaría. Pendiente confirmar si la comunicación se concretó.")
        } else if isCallRequest {
            lines.append("Solicitó coordinar una llamada. Pendiente acordar disponibilidad, sin horario nuevo confirmado.")
        } else if messages.last?.incoming == false {
            if hasCallContext { lines.append("Hubo una coordinación telefónica en el intercambio previo.") }
            lines.append("Ya se envió una respuesta. No hay una respuesta posterior del contacto en el historial observado.")
        } else {
            if hasCallContext { lines.append("Hay una coordinación telefónica previa; requiere revisar su resultado.") }
            if let stage = prospect.salesStage { lines.append("Clasificación registrada: \(stage.title).") }
            let text = messages.last?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty { lines.append("Última consulta: «\(String(text.prefix(240)))».") }
            lines.append(isInitialInquiry ? "Pendiente orientar la consulta inicial." : "Pendiente revisar esta novedad en el contexto del intercambio anterior.")
        }
        if prospect.commercialState == "Cierre realizado" { lines.append("La ficha de XPortal confirma un cierre realizado.") }
        if let date = prospect.nextFollowUp { lines.append("Seguimiento registrado: \(Cordoba.display(date)).") }
        let text = lines.joined(separator: " ").replacingOccurrences(of: "[workflow-sales-summary:", with: "[referencia:").replacingOccurrences(of: "[/workflow-sales-summary]", with: "[fin de referencia]")
        return ConversationSummary(text: String(text.prefix(2000)), sourceFingerprint: fingerprint)
    }
}

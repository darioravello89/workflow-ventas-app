import Foundation

public enum SalesStage: String, Codable, CaseIterable, Identifiable {
    case noReply, consultation, interested, tooExpensive, pendingFeature, customer, waiting, doubtful, blocked, obsolete
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .noReply: return "No respondió"
        case .consultation: return "Consulta"
        case .interested: return "Interesado"
        case .tooExpensive: return "Muy caro"
        case .pendingFeature: return "Pendiente"
        case .customer: return "Cliente"
        case .waiting: return "En espera"
        case .doubtful: return "Dudoso"
        case .blocked: return "Bloqueado"
        case .obsolete: return "Obsoleto"
        }
    }
    public var suppressesContact: Bool { self == .blocked || self == .obsolete }
    public var guidance: String {
        switch self {
        case .noReply: return "No completó nombre, teléfono y rubro."
        case .consultation: return "Pidió información y no continuó la consulta."
        case .interested: return "Respondió con interés a información adaptada a su necesidad."
        case .tooExpensive: return "Expresó una objeción de precio; conservar para alternativas futuras."
        case .pendingFeature: return "Registrar la función, módulo o integración que necesita."
        case .customer: return "Compra y cierre confirmados; permite futuras oportunidades adicionales."
        case .waiting: return "Quiere comprar y espera un evento. Programá primero el próximo seguimiento."
        case .doubtful: return "Tiene dudas o debe consultar con otra persona."
        case .blocked: return "Bloqueo o imposibilidad de contacto confirmados. Un solo tilde indica entrega sin confirmar y no prueba un bloqueo."
        case .obsolete: return "Confirmaron que el número pertenece a otra persona. No volver a contactar."
        }
    }
}

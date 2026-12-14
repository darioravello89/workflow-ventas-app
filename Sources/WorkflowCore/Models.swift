import Foundation
import CryptoKit

public enum Channel: String, Codable, CaseIterable, Identifiable {
    case whatsapp, xportal, webchat
    public var id: String { rawValue }
    public var title: String { self == .whatsapp ? "WhatsApp Web" : self == .webchat ? "Chat web de Ventas" : "WhatsApp de XPortal" }
    public var account: String { self == .whatsapp ? "Ventas" : "vendedor" }
}
public enum MessageState: String, Codable {
    case draft, approved, sending, awaitingManual, sent, delivered, read, failed, uncertain, discarded
    public var title: String {
        switch self {
        case .draft: return "Por revisar"
        case .approved: return "Aprobado"
        case .sending: return "Enviando"
        case .awaitingManual: return "Requiere envío manual"
        case .sent: return "Enviado"
        case .delivered: return "Entregado"
        case .read: return "Leído"
        case .failed: return "Fallido"
        case .uncertain: return "Resultado incierto"
        case .discarded: return "Descartado"
        }
    }
}
public struct ChatMessage: Codable, Identifiable, Equatable {
    public var id: UUID = UUID()
    public var externalID: String?
    public var text: String
    public var incoming: Bool
    public var date: Date = Date()
    public init(text: String, incoming: Bool, date: Date = Date()) { self.text = text; self.incoming = incoming; self.date = date }
}
public struct Resource: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var url: String
    public var checkedAt: Date
    public init(title: String, url: String, checkedAt: Date) { self.title = title; self.url = url; self.checkedAt = checkedAt }
}
public struct Attachment: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var name: String
    public var path: String
    public var sha256: String
    public init(name: String, path: String, sha256: String) { self.name = name; self.path = path; self.sha256 = sha256 }
}
public struct Prospect: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var phone: String
    public var verified: Bool
    public var channel: Channel
    public var business: String
    public var need: String
    public var product: String?
    public var objections: String = "Sin objeciones documentadas"
    public var commitments: String = "Sin acuerdos documentados"
    public var commercialState: String = "Sin revalidar en XPortal"
    public var databaseNotes: String?
    public var businessName: String?
    public var conversationSummary: ConversationSummary?
    public var databaseSummaryEventID: UUID?
    public var databaseTags: [String]?
    public var salesStage: SalesStage?
    public var salesStageAutomatic: Bool?
    public var salesStageSourceRevision: String?
    public var salesStageReason: String?
    public var salesStageUpdatedAt: Date?
    public var salesStageEventID: UUID?
    public var databaseProspectID: Int?
    public var databaseStageEventID: UUID?
    public var contactSuppressed: Bool { doNotContact || salesStage?.suppressesContact == true }
    public var doNotContact = false
    public var notBefore: Date?
    public var nextFollowUp: Date?
    public var followUpNote: String = ""
    public var taskState: String = "Pendiente"
    public var messages: [ChatMessage]
    public var version: Int = 1
    public var sourceID: String?
    public var sourceRevision: String?
    public var historyTruncated: Bool?
    public var syncedAt: Date
    public var demo: Bool
    public init(id: String, name: String, phone: String, verified: Bool, channel: Channel, business: String, need: String, messages: [ChatMessage], demo: Bool = false) {
        self.id = id; self.name = name; self.phone = phone; self.verified = verified; self.channel = channel; self.business = business; self.need = need; self.messages = messages; self.demo = demo; self.syncedAt = Date()
    }
}
public struct Draft: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var prospectID: String
    public var text: String
    public var objective: String
    public var conversationVersion: Int
    public var revision: Int = 1
    public var sources: [Resource] = []
    public var attachments: [Attachment] = []
    public var state: MessageState = .draft
    public var stale = false
    public init(prospectID: String, text: String, objective: String, conversationVersion: Int) {
        self.prospectID = prospectID; self.text = text; self.objective = objective; self.conversationVersion = conversationVersion
    }
}
public struct Review: Codable, Identifiable, Equatable {
    public var id: UUID
    public var draftID: UUID
    public var prospectID: String
    public var recipientName: String
    public var phone: String
    public var channel: Channel
    public var account: String
    public var text: String
    public var attachments: [Attachment]
    public var sources: [Resource]
    public var revision: Int
    public var conversationVersion: Int
    public var hash: String
    public var approvedAt: Date
    public var demo: Bool
}
public struct SendOperation: Codable, Identifiable, Equatable {
    public var id: UUID { review.id }
    public var review: Review
    public var state: MessageState
    public var updatedAt = Date()
    public var evidence: String = ""
    public var registrationPending = false
    public var registrationEvidence: String = ""
}
public struct Audit: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var at = Date()
    public var entity: String
    public var event: String
}
public struct AssistanceRequest: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var at = Date()
    public var prospectID: String
    public var draftID: UUID
    public var kind: String
    public var instruction: String
    public var state: String = "Guardada en esta Mac · no enviada al celular"
}
public struct Workspace: Codable, Equatable {
    public var schema = 1
    public var prospects: [Prospect] = []
    public var drafts: [Draft] = []
    public var operations: [SendOperation] = []
    public var audit: [Audit] = []
    public var assistanceRequests: [AssistanceRequest]?
    public var remoteReviews: [RemoteReview]?
    public init() {}
}
public enum WorkflowError: LocalizedError {
    case blocked(String)
    public var errorDescription: String? { if case .blocked(let m) = self { return m }; return nil }
}
public func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
public enum Cordoba {
    public static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Argentina/Cordoba")!; return c }
    public static func display(_ date: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "es_AR"); f.timeZone = calendar.timeZone; f.dateStyle = .medium; f.timeStyle = .short; return f.string(from: date) }
}

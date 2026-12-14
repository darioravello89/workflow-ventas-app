import Foundation

public struct InputMessage: Codable, Equatable {
    public var id: String
    public var text: String
    public var incoming: Bool
    public var date: Date
}
public struct InputConversation: Codable, Equatable {
    public var id: String
    public var name: String
    public var phone: String
    public var channel: Channel
    public var account: String
    public var messages: [InputMessage]
    public var sourceRevision: String
    public var observedAt: Date
    public var historyTruncated: Bool?
}
public struct RemoteDecision: Codable, Equatable {
    public var decision: String
    public var comment: String
}
public struct RemoteReceipt: Codable, Equatable {
    public var id: String
    public var revision: Int
    public var currentRevision: Int
    public var remoteHash: String
    public var localHash: String
    public var state: String
    public var answer: RemoteDecision?
    public var answeredAt: Date?
    public var sourceId: String
    public var sourceRevision: String
    public var deliveryMode: String?
}
public struct RemoteReview: Codable, Identifiable, Equatable {
    public var id: UUID { review.id }
    public var review: Review
    public var sourceID: String
    public var sourceRevision: String
    public var state: String
    public var remoteID: String?
    public var remoteHash: String?
    public var comment: String?
    public var sendOnApproval: Bool?
}
public struct SalesPublishBody: Encodable {
    public var draftId: String
    public var revision: Int
    public var sourceId: String
    public var sourceRevision: String
    public var phone: String
    public var channel: String
    public var account: String
    public var text: String
    public var objective: String
    public var localHash: String
    public var deliveryMode: String
    public var attachments: [String] = []
    public init(_ r: RemoteReview, objective: String) {
        draftId=r.review.draftID.uuidString.lowercased(); revision=r.review.revision; sourceId=r.sourceID; sourceRevision=r.sourceRevision
        phone=r.review.phone; channel=r.review.channel.rawValue; account=r.review.account; text=r.review.text; localHash=r.review.hash
        deliveryMode = r.sendOnApproval == true ? "approved_browser" : "manual"
        let consent = r.sendOnApproval == true ? "Al aprobar autorizás el envío de este texto al destinatario mostrado desde WhatsApp Ventas. Si la Mac está apagada, se enviará al estar disponible y verificar que la conversación no cambió. " : ""
        self.objective=consent + String(objective.prefix(max(0, 500-consent.count)))
    }
}

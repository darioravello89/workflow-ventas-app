import Foundation

public enum ConversationResponseState: String, CaseIterable, Identifiable {
    case unanswered, answered, noMessages
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .unanswered: return "Sin responder"
        case .answered: return "Respondida"
        case .noMessages: return "Sin conversación"
        }
    }
}
public enum TagMatch: String, CaseIterable { case any, all }
public extension Prospect {
    var lastConversationMessage: ChatMessage? {
        messages.enumerated().max { a, b in a.element.date == b.element.date ? a.offset < b.offset : a.element.date < b.element.date }?.element
    }
    var responseState: ConversationResponseState {
        guard let last = lastConversationMessage else { return .noMessages }
        return last.incoming ? .unanswered : .answered
    }
    var conversationTags: Set<String> {
        var values = Set(databaseTags ?? [])
        if let stage = salesStage { values.insert(stage.title) }
        return values
    }
}
/// Filters apply before stable sorting and pagination. Dates refer to the last message,
/// not a refresh or CRM import. The upper day includes the entire Córdoba calendar day.
public struct ConversationQuery: Equatable {
    public var unansweredOnly = true
    public var search = ""
    public var tags: Set<String> = []
    public var tagMatch: TagMatch = .any
    public var responseState: ConversationResponseState?
    public var salesStages: Set<SalesStage> = []
    public var from: Date?
    public var through: Date?
    public var showDemo = false
    public init() {}
    public func matches(_ p: Prospect) -> Bool {
        guard (showDemo || !p.demo), !p.messages.isEmpty else { return false }
        if unansweredOnly && p.responseState != .unanswered { return false }
        if let state = responseState, p.responseState != state { return false }
        if !salesStages.isEmpty && !salesStages.contains(where: { $0 == p.salesStage }) { return false }
        if !tags.isEmpty {
            let current = p.conversationTags
            if tagMatch == .all ? !tags.isSubset(of: current) : tags.isDisjoint(with: current) { return false }
        }
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty && !"\(p.name) \(p.phone) \(p.business) \(p.id) \(p.conversationTags.sorted().joined(separator: " "))".localizedCaseInsensitiveContains(term) { return false }
        guard let date = p.lastConversationMessage?.date else { return false }
        if let from, date < Cordoba.calendar.startOfDay(for: from) { return false }
        if let through, let end = Cordoba.calendar.date(byAdding: .day, value: 1, to: Cordoba.calendar.startOfDay(for: through)), date >= end { return false }
        return true
    }
    public func results(in prospects: [Prospect]) -> [Prospect] {
        prospects.filter(matches).sorted { a, b in
            let left = a.lastConversationMessage?.date ?? .distantPast, right = b.lastConversationMessage?.date ?? .distantPast
            return left == right ? a.id < b.id : left > right
        }
    }
}
public struct ConversationPage {
    public let total: Int, size: Int, index: Int
    public init(total: Int, size: Int, index: Int) {
        self.total = max(0, total); self.size = max(1, size)
        self.index = min(max(0, index), max(0, (max(0, total) - 1) / max(1, size)))
    }
    public var count: Int { max(1, (total + size - 1) / size) }
    public var range: Range<Int> { let start = index * size; return start..<min(total, start + size) }
    public var label: String { total == 0 ? "0 resultados" : "\(range.lowerBound + 1)–\(range.upperBound) de \(total)" }
}

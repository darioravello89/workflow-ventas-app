import Foundation

public struct BrowserSendCommand: Codable, Equatable {
    public var id: UUID
    public var instanceID: String
    public var prospectID: String
    public var draftID: UUID
    public var reviewHash: String
    public var phone: String
    public var text: String
    public var sourceRevision: String
    public var conversationVersion: Int
    public var revision: Int
    public var expiresAt: Double
}
public struct BrowserSendReceipt: Codable, Equatable {
    public var id: UUID
    public var state: String
    public var attempted: Bool
    public var messageID: String?
    public var evidence: String
    public init(id: UUID, state: String, attempted: Bool, messageID: String? = nil, evidence: String) {
        self.id = id; self.state = state; self.attempted = attempted; self.messageID = messageID; self.evidence = evidence
    }
}
/// File broker shared with the native host. Claiming is irreversible: a claimed command is never redelivered.
public struct BrowserSendBroker {
    public let root: URL
    public init(root: URL) { self.root = root }
    public func binding() throws -> [String: Any] {
        guard let data = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("browser-binding.json"))) as? [String: Any] else { throw WorkflowError.blocked("Vinculá la extensión de Ventas.") }
        return data
    }
    public func enabled() -> Bool {
        guard let b = try? binding() else { return false }
        return b["profile"] as? String == "Ventas" && b["instanceId"] is String && b["allowSending"] as? Bool == true
    }
    public func path(_ id: UUID, _ suffix: String) -> URL { root.appendingPathComponent("browser-outbox").appendingPathComponent(id.uuidString.lowercased() + suffix) }
    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func observe(instance: String, phone: String, sourceRevision: String, sendAdapter: Bool = false) throws {
        let value: [String: Any] = ["instanceID": instance, "phone": phone, "sourceRevision": sourceRevision, "sendAdapter": sendAdapter ? 1 : 0, "observedAt": Date().timeIntervalSince1970]
        let url = root.appendingPathComponent("browser-active.json")
        try JSONSerialization.data(withJSONObject: value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func receipt(_ id: UUID) -> BrowserSendReceipt? {
        guard let bytes = try? Data(contentsOf: path(id, ".receipt.json")) else { return nil }
        return try? JSONDecoder().decode(BrowserSendReceipt.self, from: bytes)
    }
    public func enqueue(_ command: BrowserSendCommand) throws {
        for suffix in [".pending.json", ".claimed.json", ".receipt.json", ".cancelled.json"] {
            guard !FileManager.default.fileExists(atPath: path(command.id, suffix).path) else { throw WorkflowError.blocked("Esta aprobación ya tiene un intento. Consultá su resultado; no se reenvía.") }
        }
        try write(command, to: path(command.id, ".pending.json"))
    }
    public func claim(instance: String, phone: String, sourceRevision: String, now: Date = Date()) throws -> BrowserSendCommand? {
        guard enabled(), (try binding())["instanceId"] as? String == instance else { return nil }
        let directory = root.appendingPathComponent("browser-outbox")
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files.filter({ $0.lastPathComponent.hasSuffix(".pending.json") }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).prefix(20) {
            guard let bytes = try? Data(contentsOf: file), let c = try? JSONDecoder().decode(BrowserSendCommand.self, from: bytes), c.instanceID == instance, c.phone == phone else { continue }
            do { try FileManager.default.moveItem(at: file, to: path(c.id, ".claimed.json")) } catch { continue }
            let workspace = try? JSONDecoder().decode(Workspace.self, from: Data(contentsOf: root.appendingPathComponent("workspace.json")))
            let p = workspace?.prospects.first(where: { $0.id == c.prospectID })
            let d = workspace?.drafts.first(where: { $0.id == c.draftID })
            let op = workspace?.operations.first(where: { $0.id == c.id })
            guard c.expiresAt > now.timeIntervalSince1970, c.phone == phone, c.sourceRevision == sourceRevision,
                  p?.contactSuppressed == false, p?.verified == true, p?.phone == phone, p?.version == c.conversationVersion,
                  d?.stale == false, d?.revision == c.revision, d?.state == .sending,
                  op?.state == .sending, op?.review.hash == c.reviewHash, op?.review.text == c.text,
                  d?.text == c.text, d?.conversationVersion == c.conversationVersion,
                  op?.review.phone == c.phone, op?.review.account == "Ventas", op?.review.channel == .whatsapp,
                  op?.review.draftID == c.draftID, op?.review.prospectID == c.prospectID,
                  p?.notBefore == nil || p!.notBefore! <= now,
                  !c.text.isEmpty, !GreetingPolicy.containsPhoneGreeting(c.text), op?.review.attachments.isEmpty == true else {
                try write(BrowserSendReceipt(id: c.id, state: "failed", attempted: false, evidence: "No se inició el envío: cambió el chat, la revisión o el permiso."), to: path(c.id, ".receipt.json"))
                continue
            }
            return c
        }
        return nil
    }
    public func record(_ result: BrowserSendReceipt, instance: String) throws {
        let c = try JSONDecoder().decode(BrowserSendCommand.self, from: Data(contentsOf: path(result.id, ".claimed.json")))
        guard c.instanceID == instance, ["sent", "failed", "uncertain"].contains(result.state),
              result.evidence.count <= 500, result.state != "failed" || !result.attempted,
              result.state != "sent" || (result.attempted && !(result.messageID ?? "").isEmpty && (result.messageID?.count ?? 1000) < 300) else { throw WorkflowError.blocked("Recibo de envío inválido.") }
        if let existing = receipt(result.id) {
            guard existing == result else { throw WorkflowError.blocked("Ya existe un resultado diferente para esta aprobación.") }
            return
        }
        try write(result, to: path(result.id, ".receipt.json"))
    }
    public func cancelUnclaimed(_ id: UUID) -> Bool {
        do { try FileManager.default.moveItem(at: path(id, ".pending.json"), to: path(id, ".cancelled.json")); return true } catch { return false }
    }
}

public struct BrowserSendTransport: VerifiedTransport {
    private let broker: BrowserSendBroker
    private let timeout: TimeInterval
    public init(root: URL, timeout: TimeInterval = 40) { broker = BrowserSendBroker(root: root); self.timeout = timeout }
    public func verify(review r: Review) async throws -> SessionCheck {
        guard !r.demo, r.channel == .whatsapp, r.account == "Ventas", r.attachments.isEmpty, r.text.count <= 4000, broker.enabled() else { throw WorkflowError.blocked("Habilitá los envíos aprobados en Conectar canales. Este adaptador envía texto de hasta 4000 caracteres por WhatsApp Ventas, sin adjuntos.") }
        let b = try broker.binding()
        guard let instance = b["instanceId"] as? String, let enabledAt = b["sendEnabledAt"] as? Double,
              enabledAt <= r.approvedAt.timeIntervalSince1970 else { throw WorkflowError.blocked("Esta aprobación es anterior a la habilitación del envío. Prepará una revisión nueva.") }
        let workspace = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: broker.root.appendingPathComponent("workspace.json")))
        guard let p = workspace.prospects.first(where: { $0.id == r.prospectID }), !p.contactSuppressed, p.verified,
              p.phone == r.phone, p.version == r.conversationVersion, let source = p.sourceRevision,
              let bytes = try? Data(contentsOf: broker.root.appendingPathComponent("browser-active.json")),
              let active = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
              active["instanceID"] as? String == instance, active["phone"] as? String == r.phone,
              active["sourceRevision"] as? String == source, let observed = active["observedAt"] as? Double,
              abs(Date().timeIntervalSince1970 - observed) < 20 else { throw WorkflowError.blocked("Esperando la lectura actual del chat de este destinatario en WhatsApp Ventas.") }
        guard active["sendAdapter"]as?Int == 1 else { throw WorkflowError.blocked("Recargá la extensión de Workflow Ventas y actualizá WhatsApp para habilitar Enviar.") }
        return SessionCheck(account: "Ventas", phone: r.phone, reviewedVersion: p.version)
    }
    public func send(review r: Review, idempotencyKey: UUID) async throws -> TransportResult {
        guard idempotencyKey == r.id else { return .failed(evidence: "Identificador de aprobación incorrecto.") }
        let b = try broker.binding()
        guard let instance = b["instanceId"] as? String, broker.enabled() else { return .failed(evidence: "Envío deshabilitado antes de iniciarse.") }
        let w = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: broker.root.appendingPathComponent("workspace.json")))
        guard let source = w.prospects.first(where: { $0.id == r.prospectID })?.sourceRevision else { return .failed(evidence: "Falta la revisión del canal.") }
        let command = BrowserSendCommand(id: r.id, instanceID: instance, prospectID: r.prospectID, draftID: r.draftID, reviewHash: r.hash, phone: r.phone, text: r.text, sourceRevision: source, conversationVersion: r.conversationVersion, revision: r.revision, expiresAt: Date().addingTimeInterval(min(timeout, 25)).timeIntervalSince1970)
        try broker.enqueue(command)
        let end = Date().addingTimeInterval(timeout)
        while Date() < end && !Task.isCancelled {
            if let receipt = broker.receipt(r.id) {
                if receipt.state == "sent", receipt.attempted, let id = receipt.messageID, !id.isEmpty { return .sent(evidence: "WhatsApp Ventas confirmó mensaje saliente: " + id) }
                if receipt.state == "failed", !receipt.attempted { return .failed(evidence: receipt.evidence) }
                return .uncertain
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        return broker.cancelUnclaimed(r.id) ? .failed(evidence: "La extensión no inició el envío. Se canceló la orden pendiente sin reintentar.") : .uncertain
    }
}

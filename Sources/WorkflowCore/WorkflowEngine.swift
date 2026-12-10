import Foundation

public struct SessionCheck {
    public var account: String
    public var phone: String
    public var reviewedVersion: Int
    public init(account: String, phone: String, reviewedVersion: Int) { self.account = account; self.phone = phone; self.reviewedVersion = reviewedVersion }
}
public enum TransportResult { case sent(evidence: String), failed(evidence: String), uncertain }
public protocol VerifiedTransport {
    /// Future adapters must verify remote account + recipient and conversation version.
    func verify(review: Review) async throws -> SessionCheck
    func send(review: Review, idempotencyKey: UUID) async throws -> TransportResult
}
@MainActor public final class WorkflowEngine {
    public private(set) var workspace: Workspace
    private let storage: WorkspaceStorage
    public init(storage: WorkspaceStorage, seed: Bool = false) throws {
        self.storage = storage
        workspace = try storage.load()
        if seed && workspace.prospects.isEmpty { workspace = DraftGenerator.demoWorkspace(); try storage.save(workspace) }
        // An interrupted side effect cannot safely be retried on startup.
        var recovered = workspace
        for i in recovered.operations.indices where [.sending, .approved].contains(recovered.operations[i].state) {
            recovered.operations[i].state = .uncertain
            recovered.operations[i].evidence = "Reinicio durante una operación. Conciliá el resultado en el canal original."
            if let j = recovered.drafts.firstIndex(where: { $0.id == recovered.operations[i].review.draftID }) { recovered.drafts[j].state = .uncertain }
        }
        if recovered != workspace { try storage.save(recovered); workspace = recovered }
    }
    private func commit(_ entity: String, _ event: String, _ change: (inout Workspace) throws -> Void) throws {
        var next = workspace
        try change(&next)
        next.audit.append(Audit(entity: entity, event: event))
        try storage.save(next)
        workspace = next
    }
    public func prospect(_ id: String) throws -> Prospect {
        guard let p = workspace.prospects.first(where: { $0.id == id }) else { throw WorkflowError.blocked("Prospecto no encontrado.") }; return p
    }
    public func draft(_ id: UUID) throws -> Draft {
        guard let d = workspace.drafts.first(where: { $0.id == id }) else { throw WorkflowError.blocked("Borrador no encontrado.") }; return d
    }
    private func locked(_ draftID: UUID) -> Bool {
        workspace.operations.contains { $0.review.draftID == draftID && $0.state != .discarded }
    }
    public func addProspect(_ p: Prospect) throws {
        guard !p.id.isEmpty, !p.name.isEmpty, p.demo || (p.verified && Self.validPhone(p.phone)) else { throw WorkflowError.blocked("Ingresá un ID estable y teléfono internacional verificado, solo dígitos, sin cambiar prefijos.") }
        guard !workspace.prospects.contains(where: { $0.id == p.id || (!p.phone.isEmpty && $0.phone == p.phone) }) else { throw WorkflowError.blocked("Ya existe el ID o teléfono. Abrí la ficha existente.") }
        try commit(p.id, "Ficha importada manualmente; no implica sincronización remota") { $0.prospects.append(p); $0.drafts.append(DraftGenerator.generate(for: p)) }
    }
    nonisolated public static func validPhone(_ phone: String) -> Bool { (8...15).contains(phone.count) && phone.allSatisfy { $0.isASCII && $0.isNumber } }
    public func edit(_ id: UUID, text: String? = nil, attachments: [Attachment]? = nil, sources: [Resource]? = nil) throws {
        guard !locked(id) else { throw WorkflowError.blocked("La revisión ya tiene una operación. Conciliá su resultado; no se puede modificar ni reenviar.") }
        try commit(id.uuidString, "Borrador editado; aprobación invalidada") { w in
            guard let i = w.drafts.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("Borrador no encontrado.") }
            if let text { w.drafts[i].text = text }
            if let attachments { w.drafts[i].attachments = attachments }
            if let sources { w.drafts[i].sources = sources }
            w.drafts[i].revision += 1; w.drafts[i].state = .draft
        }
    }
    public func requestAssistance(_ draftID: UUID, kind: String, instruction: String, editedText: String? = nil) throws {
        guard ["Cambiar enfoque", "Solicitar skill"].contains(kind), !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkflowError.blocked("Describí el enfoque o la skill que necesitás.") }
        guard !locked(draftID) else { throw WorkflowError.blocked("Conciliá primero la operación pendiente.") }
        try commit(draftID.uuidString, "Solicitud de asistencia guardada localmente; no aprueba ni envía") { w in
            guard let i = w.drafts.firstIndex(where: { $0.id == draftID }), w.drafts[i].state == .draft else { throw WorkflowError.blocked("No hay un borrador editable.") }
            let request = AssistanceRequest(prospectID: w.drafts[i].prospectID, draftID: draftID, kind: kind, instruction: instruction)
            w.assistanceRequests = (w.assistanceRequests ?? []) + [request]
            if kind == "Cambiar enfoque" {
                if let editedText { w.drafts[i].text = editedText }
                w.drafts[i].objective = instruction
                w.drafts[i].revision += 1
            }
        }
    }
    public func regenerate(_ id: String, guidance: String = "") throws {
        let p = try prospect(id)
        guard !workspace.operations.contains(where: { $0.review.prospectID == id && [.approved, .sending, .awaitingManual, .uncertain].contains($0.state) }) else { throw WorkflowError.blocked("Hay un envío pendiente de conciliación para este prospecto.") }
        try commit(id, "Nueva propuesta preparada; requiere revisión") { w in
            w.drafts.removeAll { $0.prospectID == id && [.draft, .discarded].contains($0.state) }
            w.drafts.append(DraftGenerator.generate(for: p, guidance: guidance))
        }
    }
    public func incoming(_ id: String, text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try commit(id, "Historial actualizado manualmente; revisiones anteriores desactualizadas") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("Prospecto no encontrado.") }
            w.prospects[i].messages.append(ChatMessage(text: text, incoming: true)); w.prospects[i].version += 1; w.prospects[i].syncedAt = Date()
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true }
        }
    }
    public func changeRecipient(_ id: String, phone: String, channel: Channel) throws {
        guard Self.validPhone(phone) else { throw WorkflowError.blocked("Teléfono inválido.") }
        guard !workspace.operations.contains(where: { $0.review.prospectID == id && [.approved, .sending, .awaitingManual, .uncertain].contains($0.state) }) else { throw WorkflowError.blocked("Conciliá primero la operación pendiente.") }
        try commit(id, "Identidad o canal cambió; requiere verificación y nueva revisión") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("Prospecto no encontrado.") }
            w.prospects[i].phone = phone; w.prospects[i].channel = channel; w.prospects[i].verified = false; w.prospects[i].version += 1
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true; if w.drafts[j].state == .approved { w.drafts[j].state = .draft } }
        }
    }
    public func updateContext(_ id: String, business: String, product: String, need: String, objections: String, commitments: String, notBefore: Date?) throws {
        try commit(id, "Contexto comercial actualizado; borradores requieren nueva revisión") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("Prospecto no encontrado.") }
            w.prospects[i].business = business; w.prospects[i].product = product
            w.prospects[i].need = need; w.prospects[i].objections = objections
            w.prospects[i].commitments = commitments; w.prospects[i].notBefore = notBefore
            w.prospects[i].version += 1
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true }
        }
    }
    public func setDoNotContact(_ id: String, value: Bool) throws {
        try commit(id, value ? "No contactar registrado" : "No contactar levantado por operador") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].doNotContact = value
            if value { w.prospects[i].taskState = "Cancelado por no contactar" }
        }
    }
    public func schedule(_ id: String, date: Date, note: String) throws {
        let p = try prospect(id)
        guard !p.doNotContact, p.notBefore == nil || date >= p.notBefore! else { throw WorkflowError.blocked("Respetá no contactar y la fecha acordada.") }
        try commit(id, "Seguimiento guardado localmente; no genera un envío") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].nextFollowUp = date; w.prospects[i].followUpNote = note; w.prospects[i].taskState = "Pendiente"
        }
    }
    public func discard(_ id: UUID) throws {
        guard !locked(id) else { throw WorkflowError.blocked("La operación debe conciliarse antes de descartarla.") }
        try commit(id.uuidString, "Propuesta descartada") { w in if let i = w.drafts.firstIndex(where: { $0.id == id }) { w.drafts[i].state = .discarded } }
    }
    public func review(_ id: UUID) throws -> Review {
        let d = try draft(id); let p = try prospect(d.prospectID)
        guard !locked(id), d.state == .draft else { throw WorkflowError.blocked("Esta revisión ya fue procesada.") }
        guard !p.doNotContact else { throw WorkflowError.blocked("No contactar: el envío está bloqueado.") }
        guard p.notBefore == nil || Date() >= p.notBefore! else { throw WorkflowError.blocked("Todavía no llegó la fecha acordada para contactar.") }
        guard !d.stale, d.conversationVersion == p.version else { throw WorkflowError.blocked("Llegó información nueva. Regenerá y revisá otra vez.") }
        guard p.demo || (p.verified && Self.validPhone(p.phone)) else { throw WorkflowError.blocked("La identidad y el teléfono necesitan verificación.") }
        guard !d.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkflowError.blocked("El mensaje está vacío.") }
        for a in d.attachments {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: a.path)), digest(data) == a.sha256 else { throw WorkflowError.blocked("Un adjunto cambió o ya no está disponible. Volvé a adjuntarlo y revisalo.") }
        }
        var r = Review(id: UUID(), draftID: id, prospectID: p.id, recipientName: p.name, phone: p.phone, channel: p.channel, account: p.channel.account, text: d.text, attachments: d.attachments, sources: d.sources, revision: d.revision, conversationVersion: p.version, hash: "", approvedAt: Date(), demo: p.demo)
        r.hash = try Self.fingerprint(r)
        return r
    }
    private static func fingerprint(_ r: Review) throws -> String {
        // Strip random/time fields; the hash describes exactly the approved scope.
        var stable = r; stable.id = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!; stable.approvedAt = Date(timeIntervalSince1970: 0); stable.hash = ""
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        return digest(try e.encode(stable))
    }
    private func validate(_ r: Review, check: SessionCheck) throws {
        let current = try review(r.draftID)
        guard current.hash == r.hash, r.hash == (try Self.fingerprint(r)), current.conversationVersion == r.conversationVersion else { throw WorkflowError.blocked("La revisión cambió. Cerrá y volvé a revisar.") }
        guard check.account == r.account, check.phone == r.phone, check.reviewedVersion == r.conversationVersion else { throw WorkflowError.blocked("La cuenta, el destinatario o el historial no coinciden.") }
    }
    /// The call itself is an explicit approval of the displayed immutable Review.
    public func approveAssisted(_ r: Review, check: SessionCheck) throws -> UUID {
        try validate(r, check: check)
        try commit(r.id.uuidString, "Revisión exacta aprobada para envío manual") { w in
            w.operations.append(SendOperation(review: r, state: .awaitingManual, evidence: "Sin envío automático. Verificación de cuenta y destinatario declarada por el operador."))
            if let i = w.drafts.firstIndex(where: { $0.id == r.draftID }) { w.drafts[i].state = .awaitingManual }
        }
        return r.id
    }
    /// For a future verified automatic adapter. Not exposed by current app integrations.
    public func sendApproved(_ r: Review, explicitApproval: Bool, transport: VerifiedTransport) async throws {
        guard explicitApproval, !r.demo else { throw WorkflowError.blocked("Falta aprobación explícita o se intentó enviar una demostración.") }
        let check = try await transport.verify(review: r)
        try validate(r, check: check)
        try commit(r.id.uuidString, "Aprobación e intención durable antes del envío") { w in
            w.operations.append(SendOperation(review: r, state: .sending))
            if let i = w.drafts.firstIndex(where: { $0.id == r.draftID }) { w.drafts[i].state = .sending }
        }
        let result: TransportResult
        do { result = try await transport.send(review: r, idempotencyKey: r.id) }
        catch { result = .uncertain }
        switch result {
        case .sent(let evidence): try finish(r.id, state: evidence.isEmpty ? .uncertain : .sent, evidence: evidence)
        case .failed(let evidence): try finish(r.id, state: .failed, evidence: evidence)
        case .uncertain: try finish(r.id, state: .uncertain, evidence: "Resultado desconocido. Consultá el canal original antes de cualquier decisión.")
        }
    }
    public func confirmManual(_ id: UUID, evidence: String, account: String, phone: String) throws {
        guard let op = workspace.operations.first(where: { $0.id == id }), [.awaitingManual, .uncertain].contains(op.state), !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkflowError.blocked("Falta la confirmación de envío y su referencia.") }
        guard account == op.review.account, phone == op.review.phone else { throw WorkflowError.blocked("La cuenta o el destinatario no coinciden con la revisión.") }
        try finish(id, state: .sent, evidence: (op.review.demo ? "SIMULACIÓN: " : "Confirmación manual del operador: ") + evidence)
    }
    public func approvedContent(_ id: UUID) throws -> String {
        guard let op = workspace.operations.first(where: { $0.id == id }), op.state == .awaitingManual else { throw WorkflowError.blocked("No hay una revisión manual vigente para copiar.") }
        let p = try prospect(op.review.prospectID)
        let d = try draft(op.review.draftID)
        guard !p.doNotContact, !d.stale, p.version == op.review.conversationVersion, p.phone == op.review.phone, p.channel == op.review.channel else { throw WorkflowError.blocked("La conversación o el destinatario cambió. No copies esta revisión. Conciliá el resultado pendiente.") }
        for a in op.review.attachments {
            guard let bytes = try? Data(contentsOf: URL(fileURLWithPath: a.path)), digest(bytes) == a.sha256 else { throw WorkflowError.blocked("El archivo aprobado cambió o no está disponible.") }
        }
        return op.review.text
    }
    /// Explicit reconciliation after checking the channel for absence of a send.
    /// Creates no transport effect and never authorizes a retry.
    public func confirmNotSent(_ id: UUID, evidence: String) throws {
        guard let op = workspace.operations.first(where: { $0.id == id }), [.awaitingManual, .uncertain, .failed].contains(op.state), !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkflowError.blocked("Verificá en el canal original que no hubo envío y registrá la evidencia.") }
        try commit(id.uuidString, "Ausencia de envío conciliada manualmente; exige nueva propuesta") { w in
            guard let i = w.operations.firstIndex(where: { $0.id == id }) else { return }
            w.operations[i].state = .discarded
            w.operations[i].evidence = "El operador confirmó que no se envió: " + evidence
            w.operations[i].updatedAt = Date()
            if let j = w.drafts.firstIndex(where: { $0.id == op.review.draftID }) { w.drafts[j].state = .discarded }
        }
    }
    public func markUncertain(_ id: UUID) throws {
        guard let op = workspace.operations.first(where: { $0.id == id }), op.state == .awaitingManual else { throw WorkflowError.blocked("Operación no conciliable.") }
        try finish(id, state: .uncertain, evidence: "El operador no pudo confirmar el resultado. No reintentar el envío.")
    }
    private func finish(_ id: UUID, state: MessageState, evidence: String) throws {
        try commit(id.uuidString, "Resultado registrado: \(state.title)") { w in
            guard let i = w.operations.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("No existe la intención durable.") }
            w.operations[i].state = state; w.operations[i].updatedAt = Date(); w.operations[i].evidence = evidence
            w.operations[i].registrationPending = state == .sent
            if let j = w.drafts.firstIndex(where: { $0.id == w.operations[i].review.draftID }) { w.drafts[j].state = state }
            if state == .sent, let j = w.prospects.firstIndex(where: { $0.id == w.operations[i].review.prospectID }) {
                w.prospects[j].messages.append(ChatMessage(text: w.operations[i].review.text, incoming: false))
                // Sending a WhatsApp never advances the commercial stage or schedules a task.
            }
        }
    }
    public func confirmRegistration(_ id: UUID, evidence: String) throws {
        guard !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WorkflowError.blocked("Indicá la referencia verificada de la actividad en XPortal.") }
        try commit(id.uuidString, "Registro externo confirmado manualmente; no se reenvió el mensaje") { w in
            guard let i = w.operations.firstIndex(where: { $0.id == id }), w.operations[i].state == .sent else { throw WorkflowError.blocked("Primero se debe confirmar el envío.") }
            w.operations[i].registrationPending = false; w.operations[i].registrationEvidence = evidence
        }
    }
}

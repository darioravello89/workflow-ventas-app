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
        for i in recovered.drafts.indices where GreetingPolicy.containsPhoneGreeting(recovered.drafts[i].text) {
            if recovered.drafts[i].state == .draft {
                recovered.drafts[i].text = GreetingPolicy.sanitize(recovered.drafts[i].text)
                recovered.drafts[i].revision += 1
            } else {
                // Approved snapshots and send history remain immutable; they cannot be copied again.
                recovered.drafts[i].stale = true
            }
        }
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
    public func synchronize(_ input: InputConversation) throws {
        guard input.account == input.channel.account, Self.validPhone(input.phone), input.sourceRevision.count == 64,
              !input.id.isEmpty, input.messages.count <= 500 else { throw WorkflowError.blocked("La entrada automática no tiene identidad o cuenta verificable.") }
        let id = "remote:" + input.id
        if let index=workspace.prospects.firstIndex(where: {$0.id==id}),workspace.prospects[index].sourceRevision==input.sourceRevision {
            if input.observedAt > workspace.prospects[index].syncedAt {
                var next=workspace;next.prospects[index].syncedAt=input.observedAt;try storage.save(next);workspace=next
            }
            return
        }
        guard Set(input.messages.map(\.id)).count==input.messages.count else { throw WorkflowError.blocked("La fuente devolvió identificadores de mensaje duplicados.") }
        try commit(id,"Conversación sincronizada automáticamente; se preservan estado y seguimientos") { w in
            var messages: [ChatMessage] = input.messages.map { item in
                var m=ChatMessage(text:item.text,incoming:item.incoming,date:item.date);m.externalID=item.id;return m
            }
            if let i=w.prospects.firstIndex(where: {$0.id==id}) {
                let old=w.prospects[i]
                guard old.phone==input.phone,old.channel==input.channel else { throw WorkflowError.blocked("Cambió la identidad de origen. Se requiere resolver el conflicto.") }
                let incomingIDs=Set(messages.compactMap(\.externalID))
                let older=old.messages.filter { $0.externalID != nil && !incomingIDs.contains($0.externalID!) && ($0.date < (messages.first?.date ?? Date.distantFuture)) }
                messages=older+messages
                w.prospects[i].messages=messages;w.prospects[i].version+=1;w.prospects[i].sourceRevision=input.sourceRevision;w.prospects[i].syncedAt=input.observedAt
                w.prospects[i].historyTruncated=input.historyTruncated
                for j in w.drafts.indices where w.drafts[j].prospectID==id {w.drafts[j].stale=true}
            } else {
                var p=Prospect(id:id,name:input.name.isEmpty ? input.phone : input.name,phone:input.phone,verified:true,channel:input.channel,business:"",need:"Consulta recibida por "+input.channel.title,messages:messages)
                p.sourceID=input.id;p.sourceRevision=input.sourceRevision;p.syncedAt=input.observedAt;p.historyTruncated=input.historyTruncated
                w.prospects.append(p);w.drafts.append(DraftGenerator.generate(for:p))
            }
        }
    }
    public func prepareRemoteReview(_ draftID:UUID) throws -> RemoteReview {
        let r=try review(draftID);let p=try prospect(r.prospectID)
        guard !p.demo,let source=p.sourceID,let version=p.sourceRevision else {throw WorkflowError.blocked("La aprobación móvil requiere una conversación sincronizada y una identidad verificada.")}
        guard Date().timeIntervalSince(p.syncedAt)<120 else {throw WorkflowError.blocked("La lectura del canal está desactualizada. Actualizá antes de publicar.")}
        guard r.attachments.isEmpty else {throw WorkflowError.blocked("El visor móvil de adjuntos todavía no está habilitado. Revisalos en esta Mac.")}
        if let existing=workspace.remoteReviews?.last(where: {$0.review.draftID==draftID && $0.review.hash==r.hash && !["invalidated","changes_requested"].contains($0.state)}) {return existing}
        let remote=RemoteReview(review:r,sourceID:source,sourceRevision:version,state:"publishing")
        try commit(r.id.uuidString,"Intención durable de publicación móvil; todavía sin aprobación") {w in w.remoteReviews=(w.remoteReviews ?? [])+[remote]}
        return remote
    }
    public func remoteIsCurrent(_ r:RemoteReview) -> Bool {
        guard let p=try? prospect(r.review.prospectID),let current=try? review(r.review.draftID) else{return false}
        return Date().timeIntervalSince(p.syncedAt)<120 && p.sourceRevision==r.sourceRevision && current.hash==r.review.hash
    }
    public func recordRemoteReceipt(_ reviewID:UUID, receipt:RemoteReceipt) throws {
        guard let remote=workspace.remoteReviews?.first(where: {$0.id==reviewID}) else {throw WorkflowError.blocked("No existe la publicación local.")}
        if remote.state=="approved",remote.remoteID==receipt.id,remote.remoteHash==receipt.remoteHash {return}
        guard remoteIsCurrent(remote),
              receipt.revision==remote.review.revision,receipt.currentRevision==receipt.revision,
              receipt.localHash==remote.review.hash,receipt.sourceId==remote.sourceID,receipt.sourceRevision==remote.sourceRevision,
              receipt.remoteHash.count==64,remote.remoteHash==nil || remote.remoteHash==receipt.remoteHash else {throw WorkflowError.blocked("La decisión móvil no corresponde a la revisión o conversación vigente.")}
        if remote.state=="approved" { return }
        try commit(reviewID.uuidString,"Recibo móvil verificado para la revisión exacta") {w in
            guard let i=w.remoteReviews?.firstIndex(where: {$0.id==reviewID}) else{return}
            w.remoteReviews![i].remoteID=receipt.id;w.remoteReviews![i].remoteHash=receipt.remoteHash
            if receipt.state=="answered",let answer=receipt.answer,receipt.answeredAt != nil {
                if answer.decision=="approve" {
                    w.remoteReviews![i].state="approved"
                    var r=remote.review;r.approvedAt=receipt.answeredAt!
                    w.operations.append(SendOperation(review:r,state:.awaitingManual,evidence:"Aprobación remota verificada en XPortal Mobile. Falta envío manual."))
                    if let j=w.drafts.firstIndex(where: {$0.id==r.draftID}) {w.drafts[j].state = .awaitingManual}
                } else if answer.decision=="request_changes",!answer.comment.isEmpty {
                    w.remoteReviews![i].state="changes_requested";w.remoteReviews![i].comment=answer.comment
                } else {throw WorkflowError.blocked("Respuesta móvil no válida.")}
            } else if receipt.state=="pending" {w.remoteReviews![i].state="pending"}
            else {throw WorkflowError.blocked("La consulta móvil fue reemplazada o no tiene resultado comprobado.")}
        }
    }
    public func markRemoteInvalidated(_ id:UUID) throws {
        try commit(id.uuidString,"Revisión móvil invalidada por cambios locales o entrantes") {w in
            if let i=w.remoteReviews?.firstIndex(where: {$0.id==id}) {w.remoteReviews![i].state="invalidated"}
        }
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
            if let text { w.drafts[i].text = GreetingPolicy.sanitize(text) }
            if let attachments { w.drafts[i].attachments = attachments }
            if let sources { w.drafts[i].sources = sources }
            w.drafts[i].revision += 1; w.drafts[i].state = .draft
        }
    }
    public func requestAssistance(_ draftID: UUID, kind: String, instruction: String, editedText: String? = nil) throws {
        guard ["Cambiar enfoque", "Solicitar skill", "Indicaciones"].contains(kind), !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, instruction.count <= 2000 else { throw WorkflowError.blocked("Describí el enfoque o la skill que necesitás.") }
        guard !locked(draftID) else { throw WorkflowError.blocked("Conciliá primero la operación pendiente.") }
        try commit(draftID.uuidString, "Solicitud de asistencia guardada localmente; no aprueba ni envía") { w in
            guard let i = w.drafts.firstIndex(where: { $0.id == draftID }), w.drafts[i].state == .draft else { throw WorkflowError.blocked("No hay un borrador editable.") }
            let request = AssistanceRequest(prospectID: w.drafts[i].prospectID, draftID: draftID, kind: kind, instruction: instruction)
            w.assistanceRequests = (w.assistanceRequests ?? []) + [request]
            if kind == "Cambiar enfoque" {
                if let editedText { w.drafts[i].text = GreetingPolicy.sanitize(editedText) }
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
            let saved = w.assistanceRequests?.last(where: { $0.prospectID == id && $0.kind == "Indicaciones" })?.instruction ?? ""
            w.drafts.append(DraftGenerator.generate(for: p, guidance: guidance.isEmpty ? saved : guidance))
        }
    }
    public func keepEditedReply(_ draftID:UUID) throws {
        let d=try draft(draftID),p=try prospect(d.prospectID)
        guard !locked(draftID),d.state == .draft,!p.contactSuppressed,(p.demo||p.verified)else{throw WorkflowError.blocked("No se puede actualizar este borrador: revisá la identidad o la operación pendiente.")}
        try commit(draftID.uuidString,"Texto conservado con el contexto actualizado; requiere nueva revisión") { w in
            guard let i=w.drafts.firstIndex(where:{$0.id==draftID})else{return}
            w.drafts[i].conversationVersion=p.version;w.drafts[i].revision+=1;w.drafts[i].stale=false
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
    public func importDatabaseProspects(_ rows: [DatabaseProspect]) throws {
        var next = workspace
        for row in rows where row.id > 0 {
            let phone = row.phone.filter { $0.isASCII && $0.isNumber }
            guard Self.validPhone(phone) else { continue }
            let matching = next.prospects.indices.filter { !next.prospects[$0].demo && next.prospects[$0].phone == phone }
            if let i = next.prospects.firstIndex(where: { $0.databaseProspectID == row.id }) {
                // Conversation and local decisions are authoritative here. Never overwrite them with a CRM list.
                if next.prospects[i].phone == phone { next.prospects[i].commercialState = row.stage }
            } else if matching.isEmpty {
                var p = Prospect(id: "db:\(row.id)", name: row.name.isEmpty ? row.phone : row.name, phone: phone, verified: false, channel: .xportal, business: row.business, need: "Revisar ficha e historial de XPortal antes de contactar", messages: [])
                p.databaseProspectID = row.id; p.commercialState = row.stage
                next.prospects.append(p)
            }
            if let i = next.prospects.firstIndex(where: { $0.databaseProspectID == row.id && $0.phone == phone }) {
                if let businessName = row.businessName { next.prospects[i].businessName = businessName }
                if let notes = row.notes {
                    next.prospects[i].databaseNotes = notes
                    if next.prospects[i].conversationSummary == nil, let stored = ConversationSummary.latest(in: notes) {
                        next.prospects[i].conversationSummary = stored
                        next.prospects[i].databaseSummaryEventID = stored.eventID
                    }
                }
            }
            if let i = next.prospects.firstIndex(where: { $0.databaseProspectID == row.id && $0.phone == phone }), let tags = row.tags {
                next.prospects[i].databaseTags = tags
            }
            if let i = next.prospects.firstIndex(where: { $0.databaseProspectID == row.id && $0.phone == phone }),
               let tag = row.workflowTag,
               let stage = SalesStage.allCases.first(where: { $0.title.compare(tag, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }),
               next.prospects[i].salesStageEventID == nil || next.prospects[i].salesStageEventID == next.prospects[i].databaseStageEventID {
                if next.prospects[i].salesStage != stage {
                    next.prospects[i].salesStage = stage
                    next.prospects[i].salesStageAutomatic = false
                    next.prospects[i].salesStageSourceRevision = nil
                    next.prospects[i].salesStageReason = "Etiqueta leída desde XPortal"
                    next.prospects[i].salesStageEventID = nil; next.prospects[i].databaseStageEventID = nil
                    next.prospects[i].version += 1
                    for j in next.drafts.indices where next.drafts[j].prospectID == next.prospects[i].id { next.drafts[j].stale = true }
                }
                if stage.suppressesContact {
                    next.prospects[i].doNotContact = true; next.prospects[i].nextFollowUp = nil
                    next.prospects[i].taskState = "Cancelado por \(stage.title.lowercased())"
                }
            }
        }
        if next != workspace { try storage.save(next); workspace = next }
    }
    public func linkDatabase(_ id: String, databaseID: Int, expectedPhone: String, name: String, business: String) throws {
        guard databaseID > 0 else { throw WorkflowError.blocked("Identificador de prospecto inválido.") }
        try commit(id, "Registro de prospecto verificado en BD: \(databaseID)") { w in
            // An untouched CRM placeholder is the same exact verified database ID,
            // not a second conversation. Never absorb a record with local activity.
            let placeholders = w.prospects.filter { $0.id != id && $0.databaseProspectID == databaseID }
            for placeholder in placeholders {
                guard placeholder.id == "db:\(databaseID)", placeholder.phone == expectedPhone,
                      placeholder.messages.isEmpty, placeholder.sourceID == nil,
                      placeholder.salesStageEventID == nil, !placeholder.contactSuppressed,
                      placeholder.nextFollowUp == nil,
                      !w.drafts.contains(where: { $0.prospectID == placeholder.id }),
                      !w.operations.contains(where: { $0.review.prospectID == placeholder.id }) else {
                    throw WorkflowError.blocked("La ficha ya tiene actividad local. Revisá el vínculo antes de unirla.")
                }
            }
            w.prospects.removeAll { placeholders.map(\.id).contains($0.id) }
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { throw WorkflowError.blocked("Prospecto no encontrado.") }
            guard w.prospects[i].phone == expectedPhone, w.prospects[i].verified, !w.prospects[i].demo else { throw WorkflowError.blocked("La identidad cambió mientras se registraba la ficha. Consultá el resultado en XPortal antes de vincularla.") }
            guard !w.prospects.contains(where: { $0.id != id && $0.databaseProspectID == databaseID }) else { throw WorkflowError.blocked("La ficha ya está vinculada a otro contacto. Revisá la identidad.") }
            w.prospects[i].databaseProspectID = databaseID
            w.prospects[i].name = name; w.prospects[i].business = business; w.prospects[i].version += 1
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true }
        }
    }
    public func refreshConversationSummaries() throws {
        for p in workspace.prospects where !p.demo && !p.messages.isEmpty {
            guard p.conversationSummary?.origin != .operatorEdited,
                  (p.conversationSummary?.checkedFingerprint ?? p.conversationSummary?.sourceFingerprint) != ConversationContext(p).fingerprint else { continue }
            try refreshConversationSummary(p.id)
        }
    }
    public func refreshConversationSummary(_ id: String) throws {
        let p = try prospect(id)
        guard let summary = ConversationContext(p).summary() else { return }
        guard (p.conversationSummary?.checkedFingerprint ?? p.conversationSummary?.sourceFingerprint) != summary.sourceFingerprint || p.conversationSummary?.origin != .localRules else { return }
        if var existing = p.conversationSummary, existing.origin == .localRules, existing.text == summary.text {
            existing.checkedFingerprint = summary.sourceFingerprint
            try commit(id, "Resumen revalidado: el estado no cambió; se conserva el mismo evento de notas") { w in
                guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
                w.prospects[i].conversationSummary = existing
            }
            return
        }
        try commit(id, "Resumen de estado actualizado desde el historial observado; sin IA externa") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].conversationSummary = summary
        }
    }
    public func editConversationSummary(_ id: String, text: String) throws {
        let p = try prospect(id), body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !workspace.operations.contains(where: { $0.review.prospectID == id && [.approved,.sending,.awaitingManual,.uncertain].contains($0.state) }) else { throw WorkflowError.blocked("Conciliá el envío pendiente antes de corregir el resumen del caso.") }
        guard !body.isEmpty, body.count <= 2000, !body.contains("[workflow-sales-summary:"), !body.contains("[/workflow-sales-summary]") else { throw WorkflowError.blocked("Escribí un resumen de hasta 2000 caracteres, sin marcadores de historial.") }
        let summary = ConversationSummary(text: body, sourceFingerprint: ConversationContext(p).fingerprint, origin: .operatorEdited)
        try commit(id, "Resumen de estado revisado por el operador; pendiente de verificar en BD") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].conversationSummary = summary
            w.prospects[i].version += 1
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true }
        }
    }
    public func confirmDatabaseSummary(_ id: String, eventID: UUID) throws {
        guard try prospect(id).conversationSummary?.eventID == eventID else { return }
        try commit(id, "Resumen de estado verificado en notas e historial de XPortal") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }), w.prospects[i].conversationSummary?.eventID == eventID else { return }
            w.prospects[i].databaseSummaryEventID = eventID
        }
    }
    public func confirmDatabaseStage(_ id: String, eventID: UUID) throws {
        try commit(id, "Clasificación registrada y verificada en el historial de XPortal") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }), w.prospects[i].salesStageEventID == eventID else { return }
            w.prospects[i].databaseStageEventID = eventID
        }
    }
    public func setDoNotContact(_ id: String, value: Bool) throws {
        let current = try prospect(id)
        guard value || current.salesStage?.suppressesContact != true else { throw WorkflowError.blocked("Corregí primero el estado Bloqueado u Obsoleto con evidencia nueva.") }
        try commit(id, value ? "No contactar registrado" : "No contactar levantado por operador") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].doNotContact = value
            if value { w.prospects[i].taskState = "Cancelado por no contactar" }
        }
    }
    public func enrichObservedContacts() throws {
        for p in workspace.prospects where !p.demo && p.verified && !p.contactSuppressed && p.sourceID != nil {
            let facts=ContactFacts(p)
            let name=GreetingPolicy.greeting(for:p.name)=="Hola!" ? facts.name : nil
            let business=p.business.isEmpty ? facts.business : nil
            guard name != nil || business != nil else{continue}
            try commit(p.id,"Datos mínimos relevados desde mensajes recibidos") { w in
                guard let i=w.prospects.firstIndex(where:{$0.id==p.id})else{return}
                if let name{w.prospects[i].name=name}
                if let business{w.prospects[i].business=business}
                w.prospects[i].version+=1
                for j in w.drafts.indices where w.drafts[j].prospectID==p.id{w.drafts[j].stale=true}
            }
        }
    }
    public func classify(_ id: String, stage: SalesStage, reason: String, automatic: Bool = false) throws {
        let note = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty, note.count <= 2000 else { throw WorkflowError.blocked("Registrá el motivo y la evidencia del estado (hasta 2000 caracteres).") }
        let p = try prospect(id)
        if stage == .waiting {
            guard let date = p.nextFollowUp, date > Date(), p.notBefore == nil || date >= p.notBefore! else { throw WorkflowError.blocked("Programá un seguimiento futuro que respete la fecha acordada antes de marcar En espera.") }
        }
        if p.salesStage == stage && p.salesStageReason == note {
            if p.salesStageAutomatic != automatic {
                try commit(id,"Origen de clasificación actualizado; se conserva el evento existente") { w in
                    guard let i=w.prospects.firstIndex(where:{$0.id==id})else{return}
                    w.prospects[i].salesStageAutomatic=automatic
                    w.prospects[i].salesStageSourceRevision=w.prospects[i].sourceRevision
                }
            }
            return
        }
        try commit(id, "Estado de Ventas: \(stage.title). \(note)") { w in
            guard let i = w.prospects.firstIndex(where: { $0.id == id }) else { return }
            w.prospects[i].salesStage = stage
            w.prospects[i].salesStageAutomatic = automatic
            w.prospects[i].salesStageSourceRevision = w.prospects[i].sourceRevision
            w.prospects[i].salesStageReason = note
            w.prospects[i].salesStageUpdatedAt = Date()
            w.prospects[i].salesStageEventID = UUID()
            w.prospects[i].version += 1
            if stage.suppressesContact {
                w.prospects[i].doNotContact = true
                w.prospects[i].nextFollowUp = nil
                w.prospects[i].taskState = "Cancelado por \(stage.title.lowercased())"
            }
            for j in w.drafts.indices where w.drafts[j].prospectID == id { w.drafts[j].stale = true }
        }
    }
    public func schedule(_ id: String, date: Date, note: String) throws {
        let p = try prospect(id)
        guard !p.contactSuppressed, p.notBefore == nil || date >= p.notBefore! else { throw WorkflowError.blocked("Respetá no contactar y la fecha acordada.") }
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
        guard !GreetingPolicy.containsPhoneGreeting(d.text) else { throw WorkflowError.blocked("El saludo debe decir Hola!, sin el teléfono. Corregí el borrador.") }
        guard !locked(id), d.state == .draft else { throw WorkflowError.blocked("Esta revisión ya fue procesada.") }
        guard !p.contactSuppressed else { throw WorkflowError.blocked("No contactar: el envío está bloqueado.") }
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
        guard !GreetingPolicy.containsPhoneGreeting(op.review.text) else { throw WorkflowError.blocked("La revisión anterior saluda con un teléfono. Conciliá la operación y prepará una respuesta con Hola!.") }
        let p = try prospect(op.review.prospectID)
        let d = try draft(op.review.draftID)
        if p.sourceID != nil,Date().timeIntervalSince(p.syncedAt)>120 {throw WorkflowError.blocked("La lectura del canal está desactualizada. Actualizá antes de preparar el envío.")}
        guard !p.contactSuppressed, !d.stale, p.version == op.review.conversationVersion, p.phone == op.review.phone, p.channel == op.review.channel else { throw WorkflowError.blocked("La conversación o el destinatario cambió. No copies esta revisión. Conciliá el resultado pendiente.") }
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

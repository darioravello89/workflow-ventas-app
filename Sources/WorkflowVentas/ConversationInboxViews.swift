import SwiftUI
import WorkflowCore

struct ConversationFilters: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Filtros").font(.title2.bold()); Spacer(); Button("Limpiar") { model.resetInboxFilters() }.disabled(!model.hasInboxFilters) }
            Text("Etiquetas").font(.headline)
            Picker("Coincidencia", selection: $model.tagMatch) { Text("Cualquiera").tag(TagMatch.any); Text("Todas").tag(TagMatch.all) }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if model.availableTags.isEmpty { Text("Todavía no hay etiquetas registradas.").foregroundStyle(.secondary) }
                    ForEach(model.availableTags, id: \.self) { tag in
                        Toggle(tag, isOn: Binding(get: { model.tagFilters.contains(tag) }, set: { if $0 { model.tagFilters.insert(tag) } else { model.tagFilters.remove(tag) } })).toggleStyle(.checkbox)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 150)
            Divider()
            Picker("Respuesta", selection: $model.responseFilter) {
                Text("Todos los estados").tag(Optional<ConversationResponseState>.none)
                ForEach(ConversationResponseState.allCases.filter { $0 != .noMessages }) { state in Text(state.title).tag(Optional(state)) }
            }.disabled(!model.inboxHistory)
            if !model.inboxHistory { Text("Sin responder ya está seleccionado en la bandeja.").font(.system(size: 13)).foregroundStyle(.secondary) }
            DisclosureGroup("Estado comercial") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(SalesStage.allCases) { stage in
                        Toggle(stage.title, isOn: Binding(get: { model.stageFilters.contains(stage) }, set: { if $0 { model.stageFilters.insert(stage) } else { model.stageFilters.remove(stage) } })).toggleStyle(.checkbox)
                    }
                }.padding(.top, 8)
            }
            Divider()
            Text("Fecha del último mensaje").font(.headline)
            Toggle("Desde", isOn: Binding(get: { model.filterFrom != nil }, set: { model.filterFrom = $0 ? Date() : nil })).toggleStyle(.checkbox)
            if let from = model.filterFrom { DatePicker("Desde", selection: Binding(get: { model.filterFrom ?? from }, set: { model.filterFrom = $0 }), displayedComponents: .date).labelsHidden().environment(\.timeZone, Cordoba.calendar.timeZone) }
            Toggle("Hasta", isOn: Binding(get: { model.filterThrough != nil }, set: { model.filterThrough = $0 ? Date() : nil })).toggleStyle(.checkbox)
            if let through = model.filterThrough { DatePicker("Hasta", selection: Binding(get: { model.filterThrough ?? through }, set: { model.filterThrough = $0 }), displayedComponents: .date).labelsHidden().environment(\.timeZone, Cordoba.calendar.timeZone) }
            if let from = model.filterFrom, let through = model.filterThrough, Cordoba.calendar.startOfDay(for: from) > Cordoba.calendar.startOfDay(for: through) { Text("La fecha Desde es posterior a Hasta.").foregroundStyle(.orange) }
        }.padding(22).frame(width: 340).font(.system(size: 16)).preferredColorScheme(.light)
    }
}
struct ActiveInboxFilters: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.tagFilters.sorted(), id: \.self) { tag in chip(tag) { model.tagFilters.remove(tag) } }
                if !model.stageFilters.isEmpty { chip("\(model.stageFilters.count) estados") { model.stageFilters = [] } }
                if let state = model.responseFilter { chip(state.title) { model.responseFilter = nil } }
                if model.filterFrom != nil || model.filterThrough != nil { chip("Fechas") { model.filterFrom = nil; model.filterThrough = nil } }
            }
        }
    }
    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack(spacing: 6) { Text(title); Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 9).padding(.vertical, 5).foregroundStyle(accent).background(accent.opacity(0.1), in: Capsule()) }.buttonStyle(.plain).help("Quitar filtro: " + title)
    }
}
struct FocusedConversationView: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    @State private var transcript = false
    @State private var editingSummary = false
    private var guidance: [AssistanceRequest] { (model.data.assistanceRequests ?? []).filter { $0.prospectID == prospect.id } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(prospect.displayTitle).font(.system(size: 25, weight: .bold)).lineLimit(2)
                        if let id = prospect.databaseProspectID {
                            Text("Prospecto #\(id)").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                        }
                        if prospect.hasKnownContactName && !prospect.business.isEmpty {
                            Text(prospect.business).font(.system(size: 15)).foregroundStyle(.secondary)
                        }
                    }
                    if let stage = prospect.salesStage { SalesStageBadge(stage: stage) }
                    Text(prospect.responseState.title).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6)
                        .foregroundStyle(prospect.responseState == .unanswered ? Color(red: 0.65, green: 0.26, blue: 0.03) : .secondary)
                        .background(prospect.responseState == .unanswered ? Color.orange.opacity(0.12) : Color.gray.opacity(0.08), in: Capsule())
                    Spacer(minLength: 0)
                }
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Estado de la conversación").font(.system(size: 18, weight: .semibold))
                        Spacer()
                        Button { editingSummary = true } label: { Image(systemName: "pencil") }.buttonStyle(.plain).help("Corregir resumen")
                        Button { model.refreshContextSummary(prospect.id) } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).help("Actualizar resumen desde el historial (reglas locales)")
                        Image(systemName: "sparkles").foregroundStyle(.tertiary).help("Hacer resumen con IA de la conversación · pendiente de configurar IA").accessibilityLabel("Resumen con IA pendiente de configurar")
                    }
                    if let summary = prospect.conversationSummary {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(summary.text).font(.system(size: 18)).textSelection(.enabled)
                            HStack {
                                Text(summary.origin == .localRules ? "Contexto local · sin IA" : "Resumen revisado").font(.system(size: 13)).foregroundStyle(.secondary)
                                Spacer()
                                Button("Ver conversación") { transcript.toggle() }.buttonStyle(.plain).foregroundStyle(accent)
                            }
                            if (summary.checkedFingerprint ?? summary.sourceFingerprint) != ConversationContext(prospect).fingerprint {
                                Text("Llegaron novedades. Actualizá o revisá el resumen guardado.").font(.system(size: 14)).foregroundStyle(.orange)
                            }
                            Text(prospect.databaseSummaryEventID == summary.eventID ? "Verificado en notas de XPortal" : prospect.databaseProspectID == nil ? "Guardado en esta Mac · falta vincular la ficha de BD" : "Guardado en esta Mac · pendiente de verificar en notas de la BD")
                                .font(.system(size: 13)).foregroundStyle(.secondary)
                            if let problem = model.summaryProblems[prospect.id] { Text(problem).font(.system(size: 13)).foregroundStyle(.orange) }
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.gray.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                    } else { Text("Preparando el contexto desde el historial observado…").foregroundStyle(.secondary) }
                }
                if prospect.contactSuppressed { Notice(text: "No contactar. El envío está bloqueado.", symbol: "hand.raised", color: .red) }
                if let date = prospect.notBefore, date > Date() { Notice(text: "Esperar hasta \(Cordoba.display(date)).", symbol: "calendar", color: .orange) }
                if prospect.demo { Notice(text: "Demostración. No se envían mensajes reales.", symbol: "info.circle", color: .orange) }
                DraftView(prospect: prospect)
                Divider()
                DisclosureGroup("Conversación completa", isExpanded: $transcript) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Última lectura: \(Cordoba.display(prospect.syncedAt))").font(.system(size: 14)).foregroundStyle(.secondary)
                        if prospect.historyTruncated == true { Text("El historial observado puede ser parcial.").font(.system(size: 14)).foregroundStyle(.secondary) }
                        ForEach(prospect.messages) { MessageBubble(message: $0, name: prospect.name) }
                        Button("Abrir conversación original") { model.openOriginal(prospect) }
                    }.padding(.top, 12)
                }
                Divider()
                DisclosureGroup("Datos y seguimiento") { ConversationView(prospect: prospect).padding(.top, 12) }
                Divider()
                DisclosureGroup("Indicaciones guardadas (\(guidance.count))") {
                    VStack(alignment: .leading, spacing: 12) {
                        if guidance.isEmpty { Text("Todavía no guardaste indicaciones para este contacto.").foregroundStyle(.secondary) }
                        ForEach(guidance.reversed()) { request in
                            VStack(alignment: .leading, spacing: 5) { Text(request.instruction).textSelection(.enabled); Text(Cordoba.display(request.at)).font(.system(size: 13)).foregroundStyle(.secondary) }
                            Divider()
                        }
                    }.padding(.top, 12)
                }
            }.padding(30).frame(maxWidth: 1000, alignment: .leading).frame(maxWidth: .infinity)
        }.sheet(isPresented: $editingSummary) { ConversationSummaryEditor(prospect: prospect).environmentObject(model) }
    }
}
struct ConversationSummaryEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let prospect: Prospect
    @State private var text: String
    init(prospect: Prospect) { self.prospect = prospect; _text = State(initialValue: prospect.conversationSummary?.text ?? "") }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Resumen del estado").font(.title2.bold())
            TextEditor(text: $text).font(.system(size: 18)).frame(height: 200).padding(10).overlay(RoundedRectangle(cornerRadius: 7).stroke(.quaternary))
            Text("Se conserva el historial de notas existente. El guardado en la BD se confirma después de releerlo; si no hay conexión o ficha vinculada, queda pendiente en esta Mac.").font(.system(size: 14)).foregroundStyle(.secondary)
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button("Guardar resumen") {
                model.error = nil; model.saveContextSummary(prospect.id, text: text)
                if model.error == nil { dismiss() }
            }.buttonStyle(.borderedProminent).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 2000) }
        }.padding(26).frame(width: 590)
    }
}

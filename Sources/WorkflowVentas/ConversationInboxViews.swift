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
    private var guidance: [AssistanceRequest] { (model.data.assistanceRequests ?? []).filter { $0.prospectID == prospect.id } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Text(prospect.name).font(.system(size: 25, weight: .bold)).lineLimit(2)
                    if let stage = prospect.salesStage { SalesStageBadge(stage: stage) }
                    Text(prospect.responseState.title).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6)
                        .foregroundStyle(prospect.responseState == .unanswered ? Color(red: 0.65, green: 0.26, blue: 0.03) : .secondary)
                        .background(prospect.responseState == .unanswered ? Color.orange.opacity(0.12) : Color.gray.opacity(0.08), in: Capsule())
                    Spacer(minLength: 0)
                }
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Lo último de la conversación").font(.system(size: 18, weight: .semibold))
                    if let last = prospect.lastConversationMessage {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(last.incoming ? "El contacto escribió:" : "Tu última respuesta:").font(.system(size: 14)).foregroundStyle(.secondary)
                            Text(last.text).font(.system(size: 18)).lineLimit(4).textSelection(.enabled)
                            Button("Ver conversación") { transcript.toggle() }.buttonStyle(.plain).foregroundStyle(accent)
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.gray.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                    }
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
        }
    }
}

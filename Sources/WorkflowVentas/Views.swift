import SwiftUI
import AppKit
import QuickLookUI
import WorkflowCore

private let accent = Color(red: 0.08, green: 0.48, blue: 0.43)
struct MainView: View {
    @EnvironmentObject var model: AppModel
    @State private var adding = false
    let sections = [("Por revisar", "tray.full"), ("Sin responder", "bubble.left"), ("Seguimientos", "calendar"), ("Envíos e historial", "clock.arrow.circlepath"), ("Integraciones", "point.3.connected.trianglepath.dotted")]
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.branch").font(.title2).foregroundStyle(accent)
                Text("Workflow Ventas").font(.title2.bold())
                Text("XSOFT").font(.caption.bold()).tracking(2).foregroundStyle(.secondary)
                Spacer()
                Label("Asistido · sin envío automático", systemImage: "hand.raised").font(.callout).foregroundStyle(accent)
                Button { adding = true } label: { Label("Importar prospecto", systemImage: "plus") }
            }.padding(20)
            Divider()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("TU BANDEJA").font(.caption.bold()).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 10)
                    ForEach(sections, id: \.0) { title, symbol in
                        Button { model.section = title } label: {
                            HStack { Image(systemName: symbol).frame(width: 22); Text(title); Spacer() }
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(model.section == title ? accent.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(model.section == title ? accent : .primary)
                        }.buttonStyle(.plain).padding(.horizontal, 10)
                    }
                    Divider().padding(16)
                    if model.section != "Integraciones" && model.section != "Envíos e historial" {
                        TextField("Buscar nombre, teléfono o ID", text: $model.search).textFieldStyle(.roundedBorder).padding(.horizontal, 14)
                        HStack { Text(model.section).font(.headline); Spacer(); Text("\(model.prospects.count)").foregroundStyle(.secondary) }.padding(16)
                        ScrollView {
                            LazyVStack(spacing: 8) { ForEach(model.prospects) { p in ProspectRow(prospect: p).onTapGesture { model.selectedID = p.id } } }.padding(.horizontal, 10)
                        }
                    } else { Spacer() }
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Datos locales", systemImage: "internaldrive").font(.caption.bold())
                        Text("Importación manual · sin sincronización en vivo").font(.caption).foregroundStyle(.secondary)
                        Text("Hora de Córdoba").font(.caption).foregroundStyle(.secondary)
                    }.padding(18)
                }.frame(width: 270).background(Color(nsColor: .controlBackgroundColor))
                Divider()
                if model.section == "Integraciones" { SettingsView() }
                else if model.section == "Envíos e historial" { HistoryView() }
                else if let p = model.selected {
                    ConversationView(prospect: p).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    DraftView(prospect: p).frame(width: 365)
                } else {
                    ContentUnavailableView("Elegí un prospecto", systemImage: "bubble.left.and.text.bubble.right", description: Text("Importá una ficha para preparar tu primera revisión.")).frame(maxWidth: .infinity)
                }
            }
        }.tint(accent)
        .sheet(isPresented: $adding) { ImportView().environmentObject(model) }
        .alert("No se pudo completar la acción", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("Entendido") { model.error = nil } } message: { Text(model.error ?? "") }
    }
}
struct ProspectRow: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(prospect.name).font(.headline).lineLimit(1); Spacer(); if prospect.demo { Text("DEMO").font(.system(size: 9, weight: .bold)).foregroundStyle(.orange) } }
            Text(prospect.business.isEmpty ? "Rubro pendiente" : prospect.business).font(.caption).foregroundStyle(.secondary)
            Text(prospect.messages.last?.text ?? "Sin historial importado").font(.callout).lineLimit(2).foregroundStyle(.secondary)
            HStack { Image(systemName: prospect.channel == .whatsapp ? "bubble.left.fill" : "globe"); Text(prospect.channel.account); Spacer(); if prospect.doNotContact { Image(systemName: "hand.raised.fill").foregroundStyle(.red) } }.font(.caption)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(model.selectedID == prospect.id ? accent.opacity(0.09) : Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(model.selectedID == prospect.id ? accent.opacity(0.35) : .clear))
            .contentShape(Rectangle())
    }
}
struct ConversationView: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    @State private var incoming = ""
    @State private var date = Date().addingTimeInterval(86400)
    @State private var note = "Revisar próximo paso"
    @State private var schedule = false
    @State private var editContext = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(prospect.name).font(.title.bold())
                        Text("ID \(prospect.id) · \(prospect.phone.isEmpty ? "Sin teléfono real" : prospect.phone)").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        Label(prospect.demo ? "Identidad ficticia · demostración" : (prospect.verified ? "Teléfono declarado verificado por el operador" : "Identidad sin verificar"), systemImage: prospect.demo ? "testtube.2" : "person.crop.circle.badge.checkmark").font(.caption).foregroundStyle(prospect.demo ? .orange : accent)
                    }
                    Spacer()
                    Button { model.openOriginal(prospect) } label: { Image(systemName: "arrow.up.right.square") }.help("Abrir conversación original")
                }
                HStack { Label(prospect.channel.title, systemImage: "bubble.left"); Text("· \(prospect.channel.account)") }.font(.caption).foregroundStyle(.secondary)
                if prospect.demo { Notice(text: "Ficha de ejemplo. Ninguna acción de esta ficha abre un chat ni envía mensajes reales.", symbol: "testtube.2", color: .orange) }
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Contexto comercial", systemImage: "text.alignleft").font(.headline)
                        HStack { Spacer(); Button("Editar contexto") { editContext = true } }
                        InfoLine(title: "Producto", value: prospect.product ?? "Por confirmar")
                        InfoLine(title: "Necesidad", value: prospect.need)
                        InfoLine(title: "Objeciones", value: prospect.objections)
                        InfoLine(title: "Compromisos", value: prospect.commitments)
                        InfoLine(title: "Estado comercial", value: prospect.commercialState)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Próximo seguimiento", systemImage: "calendar").font(.headline)
                        Text(prospect.nextFollowUp.map(Cordoba.display) ?? "Sin fecha local").font(.callout)
                        Text("\(prospect.taskState) · Solo local").font(.caption).foregroundStyle(.secondary)
                        if !prospect.followUpNote.isEmpty { Text(prospect.followUpNote).font(.caption) }
                    }
                    Spacer(); Button("Programar") { date = prospect.nextFollowUp ?? Date().addingTimeInterval(86400); note = prospect.followUpNote; schedule = true }.disabled(prospect.doNotContact)
                }
                if let notBefore = prospect.notBefore { Notice(text: "No contactar antes de \(Cordoba.display(notBefore)). Fecha acordada registrada.", symbol: "calendar.badge.clock", color: .orange) }
                Toggle("No contactar", isOn: Binding(get: { prospect.doNotContact }, set: { value in model.run { try $0.setDoNotContact(prospect.id, value: value) } })).toggleStyle(.checkbox)
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Text("Conversación importada").font(.headline)
                    Text("Última carga manual: \(Cordoba.display(prospect.syncedAt)) · versión \(prospect.version)").font(.caption).foregroundStyle(.secondary)
                    Text("No hay lectura en vivo. Revisá el canal original antes de aprobar.").font(.caption).foregroundStyle(.orange)
                }
                ForEach(prospect.messages) { message in
                    HStack {
                        if !message.incoming { Spacer(minLength: 30) }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(message.incoming ? prospect.name : "Ventas").font(.caption.bold()).foregroundStyle(message.incoming ? .secondary : accent)
                            Text(message.text).textSelection(.enabled).font(.body)
                            Text(Cordoba.display(message.date)).font(.system(size: 10)).foregroundStyle(.secondary)
                        }.padding(14).background(message.incoming ? Color(nsColor: .controlBackgroundColor) : accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        if message.incoming { Spacer(minLength: 30) }
                    }
                }
                Text("Agregar mensaje entrante o transcripción").font(.headline)
                TextField("Pegá el mensaje; señalá fragmentos de audio dudosos", text: $incoming, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder)
                Button("Incorporar y desactualizar borrador") { model.run { try $0.incoming(prospect.id, text: incoming) }; incoming = "" }.disabled(incoming.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("La transcripción automática de audio no está conectada.").font(.caption).foregroundStyle(.secondary)
            }.padding(24)
        }.sheet(isPresented: $editContext) { ContextEditor(prospect: prospect).environmentObject(model) }
        .sheet(isPresented: $schedule) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Programar revisión").font(.title2.bold())
                DatePicker("Fecha y hora de Córdoba", selection: $date).environment(\.timeZone, Cordoba.calendar.timeZone)
                TextField("Acción y motivo", text: $note).textFieldStyle(.roundedBorder)
                Text("Se guarda un pendiente local. No envía mensajes ni actualiza XPortal.").font(.caption).foregroundStyle(.secondary)
                HStack { Button("Cancelar") { schedule = false }; Spacer(); Button("Guardar pendiente") { model.run { try $0.schedule(prospect.id, date: date, note: note) }; schedule = false }.buttonStyle(.borderedProminent) }
            }.padding(28).frame(width: 480)
        }
    }
}
struct InfoLine: View { let title: String; let value: String; var body: some View { VStack(alignment: .leading, spacing: 3) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value.isEmpty ? "Sin documentar" : value).font(.callout).textSelection(.enabled) } } }
struct Notice: View { let text: String; let symbol: String; let color: Color; var body: some View { Label(text, systemImage: symbol).font(.caption).foregroundStyle(color).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 8)) } }
struct DraftView: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    @State private var review: Review?
    @State private var guidance = ""
    @State private var linkTitle = ""
    @State private var linkURL = ""
    @State private var addingLink = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Tu próxima respuesta").font(.title3.bold())
                if let d = model.currentDraft {
                    HStack { Text(d.state.title).font(.caption.bold()).foregroundStyle(accent); Spacer(); Text("Revisión \(d.revision)").font(.caption).foregroundStyle(.secondary) }
                    if d.stale { Notice(text: "El historial cambió. Regenerá y revisá una nueva propuesta.", symbol: "exclamationmark.triangle", color: .orange) }
                    Text(d.objective).font(.callout).foregroundStyle(.secondary)
                    TextEditor(text: Binding(get: { d.text }, set: { text in model.run { try $0.edit(d.id, text: text) } }))
                        .font(.body).frame(minHeight: 220).padding(8).background(.background, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary)).disabled(d.state != .draft)
                    Text("Enlaces y adjuntos de esta revisión").font(.headline)
                    ForEach(d.sources) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Link(source.title, destination: URL(string: source.url) ?? URL(string: "https://xsoft-sistemas.com")!).font(.callout)
                            Text(source.url).font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                            Text("Fuente revisada: \(Cordoba.display(source.checkedAt))").font(.caption2).foregroundStyle(.secondary)
                            if d.state == .draft { Button("Quitar referencia") { model.run { try $0.edit(d.id, sources: d.sources.filter { $0.id != source.id }) } }.font(.caption) }
                        }
                    }
                    ForEach(d.attachments) { file in
                        HStack { Button { NSWorkspace.shared.open(URL(fileURLWithPath: file.path)) } label: { Label(file.name, systemImage: "doc") }; Spacer(); if d.state == .draft { Button { model.run { try $0.edit(d.id, attachments: d.attachments.filter { $0.id != file.id }) } } label: { Image(systemName: "xmark") } } }
                    }
                    if d.state == .draft {
                        HStack { Button("Adjuntar archivo") { model.attach(d) }; Button("Agregar enlace") { addingLink = true } }
                        Text("Las referencias se incluyen en el texto al agregarlas. Revisá enlaces, archivos y precios antes de aprobar.").font(.caption).foregroundStyle(.secondary)
                        Divider()
                        TextField("Indicación para la nueva propuesta", text: $guidance).textFieldStyle(.roundedBorder)
                        Button("Regenerar propuesta local") { model.run { try $0.regenerate(prospect.id, guidance: guidance) } }
                        Text("Asistencia con reglas locales, sin proveedor de IA. La indicación queda como guía para tu edición.").font(.caption).foregroundStyle(.secondary)
                        Button { do { review = try model.engine?.review(d.id) } catch { model.error = error.localizedDescription } } label: { Label(prospect.demo ? "Revisar simulación" : "Revisar y confirmar", systemImage: "checkmark.shield").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large).disabled(d.stale || prospect.doNotContact)
                        HStack { Button("Descartar") { model.run { try $0.discard(d.id) } }; Spacer(); Button("Posponer 1 día") { model.run { try $0.schedule(prospect.id, date: Date().addingTimeInterval(86400), note: "Revisar borrador pospuesto") } } }.disabled(prospect.doNotContact)
                    } else if let op = model.currentOperation, op.review.draftID == d.id { OperationView(operation: op) }
                    if [.sent, .discarded, .failed].contains(d.state) { Button("Preparar otra respuesta") { model.run { try $0.regenerate(prospect.id) } } }
                } else { Text("No hay propuesta preparada."); Button("Preparar respuesta") { model.run { try $0.regenerate(prospect.id) } } }
                Spacer(minLength: 12)
                Notice(text: "Vos controlás el envío. Aprobar una revisión no autoriza mensajes futuros.", symbol: "hand.raised", color: accent)
            }.padding(22)
        }.background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        .sheet(item: $review) { ReviewView(review: $0).environmentObject(model) }
        .sheet(isPresented: $addingLink) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Agregar fuente verificada").font(.title2.bold())
                TextField("Título", text: $linkTitle); TextField("URL pública https://", text: $linkURL)
                Text("Confirmás que revisaste esta fuente hoy. No incluyas enlaces privados ni credenciales.").font(.caption)
                HStack { Button("Cancelar") { addingLink = false }; Spacer(); Button("Agregar a la revisión") {
                    guard let url = URL(string: linkURL), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil, !linkTitle.isEmpty, let d = model.currentDraft else { model.error = "Ingresá título y URL HTTPS válida."; return }
                    model.run { try $0.edit(d.id, text: d.text + "\n" + linkURL, sources: d.sources + [Resource(title: linkTitle, url: linkURL, checkedAt: Date())]) }; addingLink = false; linkURL = ""; linkTitle = ""
                } }
            }.padding(28).frame(width: 460).textFieldStyle(.roundedBorder)
        }
    }
}

struct ContextEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let prospect: Prospect
    @State private var business: String
    @State private var product: String
    @State private var need: String
    @State private var objections: String
    @State private var commitments: String
    @State private var waiting: Bool
    @State private var notBefore: Date
    init(prospect: Prospect) {
        self.prospect = prospect
        _business = State(initialValue: prospect.business); _product = State(initialValue: prospect.product ?? "")
        _need = State(initialValue: prospect.need); _objections = State(initialValue: prospect.objections)
        _commitments = State(initialValue: prospect.commitments); _waiting = State(initialValue: prospect.notBefore != nil)
        _notBefore = State(initialValue: prospect.notBefore ?? Date().addingTimeInterval(86400))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Contexto comercial comprobado").font(.title2.bold())
            Form {
                TextField("Rubro", text: $business)
                TextField("Producto (si está confirmado)", text: $product)
                TextField("Necesidad", text: $need, axis: .vertical).lineLimit(2...4)
                TextField("Objeciones", text: $objections, axis: .vertical).lineLimit(2...4)
                TextField("Compromisos", text: $commitments, axis: .vertical).lineLimit(2...4)
                Toggle("Acordó no contactar antes de una fecha", isOn: $waiting)
                if waiting { DatePicker("No contactar antes de", selection: $notBefore).environment(\.timeZone, Cordoba.calendar.timeZone) }
            }.textFieldStyle(.roundedBorder)
            Text("Solo datos sustentados por el historial. No cambia el estado comercial de XPortal. Guardar desactualiza la propuesta anterior y exige una nueva revisión.").font(.caption).foregroundStyle(.secondary)
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button("Guardar contexto local") {
                model.run { try $0.updateContext(prospect.id, business: business, product: product, need: need, objections: objections, commitments: commitments, notBefore: waiting ? notBefore : nil) }; dismiss()
            }.buttonStyle(.borderedProminent) }
        }.padding(28).frame(width: 620)
    }
}

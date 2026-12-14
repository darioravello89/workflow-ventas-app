import SwiftUI
import AppKit
import WorkflowCore

let accent = Color(red: 0.04, green: 0.44, blue: 0.72)
struct MainView: View {
    @EnvironmentObject var model: AppModel
    @State private var adding = false
    @State private var filtering = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(nsImage: XSoftBrand.mark).resizable().scaledToFit().frame(width: 30, height: 34)
                Text("XSoft").font(.system(size: 20, weight: .semibold))
                Divider().frame(height: 25).padding(.horizontal, 6)
                Text("Workflow Ventas").font(.system(size: 23, weight: .bold))
                Spacer()
                Button { model.showConnection = true } label: {
                    Label(model.databaseConfigured ? "Conectado" : "Revisar conexión", systemImage: model.databaseConfigured ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .font(.system(size: 15)).foregroundStyle(model.databaseConfigured ? Color.green : Color.orange)
                }.buttonStyle(.plain).help(model.readerStatus + " · " + model.databaseStatus)
                Divider().frame(height: 24)
                Button { model.section = "Integraciones" } label: { Image(systemName: "gearshape").font(.system(size: 20)) }.buttonStyle(.plain).help("Configuración")
            }.padding(.horizontal, 24).frame(height: 68)
            Divider()
            HStack(spacing: 0) {
                sidebar.disabled(model.sendingBusy)
                Divider()
                Group {
                    if model.section == "Integraciones" { SettingsView() }
                    else if model.section == "Envíos e historial" { HistoryView() }
                    else if let p = model.selected { FocusedConversationView(prospect: p).id(p.id) }
                    else { ContentUnavailableView(model.prospects.isEmpty ? "No hay conversaciones en esta vista" : "Elegí una conversación", systemImage: "bubble.left.and.bubble.right", description: Text(model.hasInboxFilters ? "Probá cambiar los filtros o consultar el historial." : "Las conversaciones detectadas aparecerán automáticamente.")) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.background(.white).tint(accent).preferredColorScheme(.light)
        .onChange(of: model.selectedID) { _, _ in model.requestSelectedRefresh() }
        .onChange(of: model.inboxQuery) { _, _ in model.reconcileInbox(resetPage: true) }
        .onChange(of: model.data.prospects) { _, _ in model.reconcileInbox() }
        .onAppear { model.reconcileInbox() }
        .sheet(isPresented: $adding) { ImportView().environmentObject(model) }
        .sheet(isPresented: $model.showConnection) { ConnectionView().environmentObject(model) }
        .alert("No se pudo completar la acción", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("Entendido") { model.error = nil } } message: { Text(model.error ?? "") }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                InboxTabs(history: model.inboxHistory) { model.selectInbox(history: $0) }
                Button { filtering.toggle() } label: {
                    Image(systemName: model.hasInboxFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle").font(.system(size: 23)).frame(width: 34, height: 36)
                }.buttonStyle(.plain).help("Filtrar por etiquetas, fechas y estado").accessibilityLabel("Filtros de conversaciones")
                    .popover(isPresented: $filtering, arrowEdge: .trailing) { ConversationFilters().environmentObject(model) }
            }
            TextField("Buscar contacto…", text: $model.search).textFieldStyle(.roundedBorder).font(.system(size: 17)).accessibilityLabel("Buscar contacto")
            if model.hasInboxFilters { ActiveInboxFilters().environmentObject(model) }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.pagedProspects) { p in
                            Button { model.selectedID = p.id; model.section = model.inboxHistory ? "Historial" : "Sin responder" } label: { ProspectRow(prospect: p) }.buttonStyle(.plain).id(p.id)
                            Divider().padding(.horizontal, 8)
                        }
                    }
                }.onChange(of: model.pagination.index) { _, _ in if let first = model.pagedProspects.first { proxy.scrollTo(first.id, anchor: .top) } }
            }
            if model.prospects.isEmpty { Text("Sin resultados").foregroundStyle(.secondary).frame(maxWidth: .infinity) }
            HStack {
                Text(model.pagination.label).font(.system(size: 14)).foregroundStyle(.secondary)
                Spacer()
                Button { model.inboxPage = model.pagination.index - 1; model.reconcileInbox() } label: { Image(systemName: "chevron.left") }.disabled(model.pagination.index == 0).accessibilityLabel("Página anterior")
                Button { model.inboxPage = model.pagination.index + 1; model.reconcileInbox() } label: { Image(systemName: "chevron.right") }.disabled(model.pagination.index + 1 >= model.pagination.count).accessibilityLabel("Página siguiente")
            }
            Divider()
            HStack {
                Button { model.section = "Envíos e historial" } label: { Label("Registro de envíos", systemImage: "clock.arrow.circlepath") }.buttonStyle(.plain).font(.system(size: 15))
                Spacer()
                Menu { Button("Configuración") { model.section = "Integraciones" }; Button("Carga manual opcional") { adding = true } } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 24)
            }
        }.padding(18).frame(width: 310).background(Color(red: 0.985, green: 0.99, blue: 1))
    }
}
struct InboxTabs: View {
    let history: Bool
    let select: (Bool) -> Void
    var body: some View {
        HStack(spacing: 0) {
            tab("Sin responder", selected: !history) { select(false) }
            Rectangle().fill(Color.gray.opacity(0.25)).frame(width: 1)
            tab("Historial", selected: history) { select(true) }
        }.frame(height: 38).background(.white).clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
            .accessibilityElement(children: .contain).accessibilityLabel("Vista de conversaciones")
    }
    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.system(size: 15, weight: selected ? .semibold : .regular)).lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(selected ? Color.white : Color.primary).background(selected ? accent : .clear) }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct ProspectRow: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(prospect.displayTitle).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if let stage = prospect.salesStage { SalesStageBadge(stage: stage, compact: true) }
            }
            Text(prospect.conversationSummary?.text ?? prospect.lastConversationMessage?.text ?? "Sin mensajes").font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(1)
        }.padding(.horizontal, 12).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
            .background(model.selectedID == prospect.id ? accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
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
    @State private var classifying = false
    @State private var registeringDatabase = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !prospect.business.isEmpty { InfoLine(title: "Rubro", value: prospect.business) }
            if !prospect.need.isEmpty { InfoLine(title: "Necesidad", value: prospect.need) }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Próximo paso").font(.system(size: 17, weight: .semibold))
                        Text(prospect.followUpNote.isEmpty ? "Revisar la respuesta sugerida" : prospect.followUpNote).font(.system(size: 16))
                        Text(prospect.nextFollowUp.map(Cordoba.display) ?? "Sin fecha").font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                    Spacer(); Button("Programar") { date = prospect.nextFollowUp ?? Date().addingTimeInterval(86400); note = prospect.followUpNote; schedule = true }.disabled(prospect.contactSuppressed)
                }.padding(14).background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                Divider()
                DisclosureGroup("Ficha y contexto comercial") {
                    VStack(alignment: .leading, spacing: 14) {
                        InfoLine(title: "Identidad", value: "\(prospect.id)\n\(prospect.phone.isEmpty ? "Sin teléfono real" : prospect.phone)")
                        Text(prospect.demo ? "Identidad ficticia" : (prospect.verified ? "Teléfono verificado" : "Identidad sin verificar")).font(.system(size: 14)).foregroundStyle(.secondary)
                        InfoLine(title: "Producto", value: prospect.product ?? "Por confirmar")
                        if let notes = prospect.databaseNotes, !notes.isEmpty { DisclosureGroup("Notas de XPortal") { Text(notes).font(.system(size: 14)).textSelection(.enabled) } }
                        InfoLine(title: "Objeciones", value: prospect.objections)
                        InfoLine(title: "Compromisos", value: prospect.commitments)
                        HStack { Text("Estado de Ventas: " + (prospect.salesStage?.title ?? "Sin clasificar")); Spacer(); Button("Clasificar") { classifying = true } }
                        if let reason = prospect.salesStageReason { InfoLine(title: "Motivo", value: reason) }
                        Text(prospect.salesStageEventID != nil && prospect.salesStageEventID == prospect.databaseStageEventID ? "Clasificación verificada en el historial de XPortal" : "Clasificación local · pendiente de registrar en XPortal").font(.system(size: 14)).foregroundStyle(.secondary)
                        if let databaseID = prospect.databaseProspectID {
                            InfoLine(title: "Ficha en la BD", value: "Prospecto #\(databaseID)")
                        } else {
                            Button("Registrar prospecto en la BD") { registeringDatabase = true }.disabled(!model.databaseConfigured || prospect.demo || !prospect.verified)
                        }
                        InfoLine(title: "Etapa de XPortal", value: prospect.commercialState)
                        InfoLine(title: "Seguimiento", value: prospect.taskState)
                        Button("Editar contexto") { editContext = true }
                        Toggle("No contactar", isOn: Binding(get: { prospect.doNotContact }, set: { value in model.run { try $0.setDoNotContact(prospect.id, value: value) } })).toggleStyle(.checkbox)
                    }.padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading)
                }
                DisclosureGroup("Agregar mensaje o transcripción") {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Pegá el mensaje y señalá las dudas del audio", text: $incoming, axis: .vertical).lineLimit(3...6).textFieldStyle(.roundedBorder)
                        Button("Guardar mensaje recibido") { model.run { try $0.incoming(prospect.id, text: incoming) }; incoming = "" }.disabled(incoming.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Text("Desactualiza el borrador. Transcripción automática pendiente.").font(.system(size: 14)).foregroundStyle(.secondary)
                    }.padding(.top, 10)
                }
        }.sheet(isPresented: $editContext) { ContextEditor(prospect: prospect).environmentObject(model) }
        .sheet(isPresented: $classifying) { SalesStageEditor(prospect: prospect).environmentObject(model) }
        .sheet(isPresented: $registeringDatabase) { DatabaseRegistrationView(prospect: prospect).environmentObject(model) }
        .sheet(isPresented: $schedule) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Programar revisión").font(.title2.bold())
                DatePicker("Fecha y hora de Córdoba", selection: $date).environment(\.timeZone, Cordoba.calendar.timeZone)
                TextField("Próximo paso", text: $note).textFieldStyle(.roundedBorder)
                Text("Pendiente local. No envía mensajes ni actualiza XPortal.").font(.system(size: 14)).foregroundStyle(.secondary)
                HStack { Button("Cancelar") { schedule = false }; Spacer(); Button("Guardar") { model.run { try $0.schedule(prospect.id, date: date, note: note) }; schedule = false }.buttonStyle(.borderedProminent) }
            }.padding(28).frame(width: 480)
        }
    }
}
struct MessageBubble: View {
    let message: ChatMessage
    let name: String
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message.incoming ? "Cliente" : "Vos").font(.system(size:14,weight:.semibold)).foregroundStyle(message.incoming ? Color.primary : accent)
            Text(message.text).font(.system(size:17)).lineLimit(compact ? 5 : nil).textSelection(.enabled)
            Text(Cordoba.display(message.date)).font(.system(size:14)).foregroundStyle(.secondary)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(message.incoming ? Color(nsColor: .controlBackgroundColor) : accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}
struct InfoLine: View { let title: String; let value: String; var body: some View { VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 14)).foregroundStyle(.secondary); Text(value.isEmpty ? "Sin documentar" : value).font(.system(size: 16)).textSelection(.enabled) } } }
struct Notice: View { let text: String; let symbol: String; let color: Color; var body: some View { Label(text, systemImage: symbol).font(.system(size: 14)).foregroundStyle(color).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 8)) } }
struct DraftView: View {
    @EnvironmentObject var model: AppModel
    let prospect: Prospect
    @State private var review: Review?
    @State private var linkTitle = ""
    @State private var linkURL = ""
    @State private var addingLink = false
    @State private var assistanceKind: String?
    @State private var writing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
                Text("Respuesta sugerida").font(.system(size:20,weight:.bold))
                if let d = model.currentDraft {
                    if d.state != .draft { Text(d.state.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(accent) }
                    if d.stale {Notice(text:"Llegaron mensajes nuevos. Tu texto se conservó; revisá el chat antes de usarlo.",symbol:"exclamationmark.triangle",color:.orange)}
                    if d.text.isEmpty && !writing {
                        Text(d.objective).font(.system(size:18)).foregroundStyle(.secondary).padding(.vertical,12)
                        Button("Escribir un mensaje") {writing=true}
                        if d.objective.contains("audio") {Button("Abrir mensaje original") {model.openOriginal(prospect)}}
                    } else {
                        TextEditor(text: Binding(get: { d.text }, set: { text in model.run { try $0.edit(d.id, text: text) } }))
                            .font(.system(size: 19)).frame(height: 160).padding(10).background(.background, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary)).disabled(d.state != .draft || model.sendingBusy)
                    }
                    if d.state == .draft {
                        HStack(spacing: 18) {
                            Button("Dar indicaciones a la IA") { assistanceKind = "Indicaciones" }.buttonStyle(.plain).foregroundStyle(accent)
                            Spacer()
                            Button("Otra sugerencia") { model.run { try $0.regenerate(prospect.id) } }.buttonStyle(.plain).foregroundStyle(accent)
                            if !d.text.isEmpty {
                                Button { Task { await model.approveAndSend() } } label: {
                                    Label(model.sendingBusy ? "Enviando…" : "Enviar", systemImage: "paperplane")
                                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                                        .frame(minWidth: 105, minHeight: 42).padding(.horizontal, 10)
                                        .background(accent, in: RoundedRectangle(cornerRadius: 7))
                                }.buttonStyle(.plain).disabled(model.sendingBusy || d.stale || prospect.contactSuppressed || prospect.demo)
                                    .opacity(model.sendingBusy || d.stale || prospect.contactSuppressed || prospect.demo ? 0.45 : 1)
                            }
                        }.disabled(model.sendingBusy)
                        if !model.sendStatus.isEmpty { Text(model.sendStatus).font(.system(size: 15)).foregroundStyle(.secondary).textSelection(.enabled) }
                        if d.stale {HStack {
                            Button("Conservar mi texto") {model.run{try $0.keepEditedReply(d.id)}}
                            Button("Nueva sugerencia") {model.run{try $0.regenerate(prospect.id)}}
                        }}
                    } else if let op = model.currentOperation, op.review.draftID == d.id { OperationView(operation: op) }
                    if [.sent, .discarded, .failed].contains(d.state) { Button("Preparar otra respuesta") { model.run { try $0.regenerate(prospect.id) } } }
                    DisclosureGroup("Más opciones") { VStack(alignment: .leading, spacing: 16) {
                        if !prospect.demo,prospect.sourceID != nil,!d.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("Pedir aprobación en el celular") {Task {await model.publishCurrentReview()}}.disabled(model.remoteBusy || d.stale)
                            if let remote=model.data.remoteReviews?.last(where:{$0.review.draftID==d.id}) {
                                Text(remote.state=="pending" ? "Pendiente en XPortal Mobile" : remote.state=="publishing" ? "Publicación por comprobar" : remote.state=="changes_requested" ? "Cambios pedidos: \(remote.comment ?? "")" : remote.state).font(.system(size:14)).foregroundStyle(.secondary)
                            }
                        }
                    DisclosureGroup("Material (\(d.attachments.count) archivos · \(d.sources.count) enlaces)") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(d.sources) { s in
                                VStack(alignment: .leading, spacing: 4) {
                                    Link(s.title, destination: URL(string: s.url) ?? URL(string: "https://xsoft-sistemas.com")!)
                                    Text("Revisada: \(Cordoba.display(s.checkedAt))").font(.system(size: 13)).foregroundStyle(.secondary)
                                    if d.state == .draft { Button("Quitar referencia") { model.run { try $0.edit(d.id, sources: d.sources.filter { $0.id != s.id }) } }.font(.system(size: 14)) }
                                }
                            }
                            ForEach(d.attachments) { f in
                                HStack { Button(f.name) { NSWorkspace.shared.open(URL(fileURLWithPath: f.path)) }; Spacer(); if d.state == .draft { Button { model.run { try $0.edit(d.id, attachments: d.attachments.filter { $0.id != f.id }) } } label: { Image(systemName: "xmark") } } }
                            }
                            if d.state == .draft { HStack { Button("Adjuntar archivo") { model.attach(d) }; Button("Agregar enlace") { addingLink = true } } }
                        }.padding(.top, 10)
                    }
                    DisclosureGroup("Objetivo y más opciones") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(d.objective).font(.system(size: 16)).foregroundStyle(.secondary)
                            Text("Propuesta local, sin IA externa. Revisión \(d.revision).").font(.system(size: 14)).foregroundStyle(.secondary)
                            if d.state == .draft {
                                Button("Regenerar con reglas locales") { model.run { try $0.regenerate(prospect.id) } }
                                HStack { Button("Descartar") { model.run { try $0.discard(d.id) } }; Button("Posponer 1 día") { model.run { try $0.schedule(prospect.id, date: Date().addingTimeInterval(86400), note: "Revisar borrador pospuesto") } } }
                            }
                        }.padding(.top, 10)
                    }
                    DisclosureGroup("Aprobación desde el celular") { RemoteApprovalInfo().padding(.top, 10) }
                    }}
                } else { Text("No hay propuesta preparada."); Button("Preparar respuesta") { model.run { try $0.regenerate(prospect.id) } } }
                Text("Vos decidís cuándo enviar.").font(.system(size: 14)).foregroundStyle(.secondary)
        }.padding(.vertical, 8)
        .sheet(item: $review) { ReviewView(review: $0).environmentObject(model) }
        .sheet(isPresented: Binding(get: { assistanceKind != nil }, set: { if !$0 { assistanceKind = nil } })) {
            if let d = model.currentDraft, let kind = assistanceKind { AssistanceEditor(draft: d, kind: kind).environmentObject(model) }
        }
        .sheet(isPresented: $addingLink) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Agregar fuente verificada").font(.title2.bold())
                TextField("Título", text: $linkTitle); TextField("URL pública https://", text: $linkURL)
                Text("Confirmás que revisaste esta fuente hoy.").font(.system(size: 14))
                HStack { Button("Cancelar") { addingLink = false }; Spacer(); Button("Agregar") {
                    guard let url = URL(string: linkURL), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil, !linkTitle.isEmpty, let d = model.currentDraft else { model.error = "Ingresá título y URL HTTPS válida."; return }
                    model.run { try $0.edit(d.id, text: d.text + "\n" + linkURL, sources: d.sources + [Resource(title: linkTitle, url: linkURL, checkedAt: Date())]) }; addingLink = false; linkURL = ""; linkTitle = ""
                } }
            }.padding(28).frame(width: 460).textFieldStyle(.roundedBorder)
        }
    }
}
struct AssistanceEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let draft: Draft
    let kind: String
    @State private var instruction = ""
    @State private var text: String
    init(draft: Draft, kind: String) { self.draft = draft; self.kind = kind; _text = State(initialValue: draft.text) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(kind == "Indicaciones" ? "Indicaciones para este contacto" : kind == "Cambiar enfoque" ? "Cambiar el enfoque" : "Pedir una nueva skill").font(.title2.bold())
            TextField(kind == "Indicaciones" ? "Qué debe recordar para próximas respuestas?" : kind == "Cambiar enfoque" ? "Qué enfoque querés darle?" : "Qué debería poder hacer la skill?", text: $instruction, axis: .vertical).lineLimit(3...5).textFieldStyle(.roundedBorder)
            if kind == "Cambiar enfoque" { Text("Ajustá el mensaje").font(.system(size: 17, weight: .semibold)); TextEditor(text: $text).frame(height: 180).border(.quaternary) }
            Text(kind == "Indicaciones" ? "Se guardan para este contacto en esta Mac. La interpretación con IA y la sincronización de estas indicaciones con XPortal todavía están pendientes." : kind == "Cambiar enfoque" ? "Guardás el enfoque y tu texto editado. Después deberás revisar y aprobar la nueva versión." : "La solicitud queda registrada en esta Mac. No instala ni ejecuta una skill y todavía no se envía a XPortal Mobile.").font(.system(size: 14)).foregroundStyle(.secondary)
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button(kind == "Indicaciones" ? "Guardar indicación" : kind == "Cambiar enfoque" ? "Guardar nueva versión" : "Guardar solicitud") {
                model.run { try $0.requestAssistance(draft.id, kind: kind, instruction: instruction, editedText: kind == "Cambiar enfoque" ? text : nil) }; if model.error == nil { dismiss() }
            }.buttonStyle(.borderedProminent).disabled(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }.padding(28).frame(width: 580)
    }
}
struct RemoteApprovalInfo: View {
    @EnvironmentObject var model:AppModel
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("XPortal Mobile · iPhone y Android").font(.headline)
            Text(model.mobileStatus).foregroundStyle(.secondary)
            Text("La propuesta aparece en la bandeja existente de WORKFLOW del revisor autorizado. Aprobar o pedir cambios vuelve a esta revisión exacta. El envío permanece asistido.").font(.system(size:14)).foregroundStyle(.secondary)
            Button(model.api.signedIn ? "Actualizar decisiones" : "Conectar XPortal") {if model.api.signedIn {Task {await model.sync()}} else {model.showConnection=true}}
        }
    }
}
struct ConnectionView:View {
    @EnvironmentObject var model:AppModel
    @Environment(\.dismiss) var dismiss
    @State private var username="vendedor"
    @State private var password=""
    var body:some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {Text("Conectar Ventas").font(.title2.bold());Spacer();Button("Cerrar") {dismiss()}}
            DatabaseConnectionView()
            Divider()
            DisclosureGroup("XPortal y aprobación desde el celular") {
            Text("XPortal usa una sesión propia y guarda sus tokens en el Llavero de esta Mac.").foregroundStyle(.secondary)
            if !model.sessionPersistenceNote.isEmpty { Text(model.sessionPersistenceNote).font(.system(size: 14)).foregroundStyle(.secondary) }
            if model.api.signedIn {
                Text(model.connectionStatus)
                Button("Actualizar ahora") {Task {await model.sync()}}
                Button("Cerrar sesión") {Task {await model.disconnect()}}
            } else {
                TextField("Usuario de XPortal",text:$username).textFieldStyle(.roundedBorder)
                SecureField("Contraseña",text:$password).textFieldStyle(.roundedBorder)
                Button(model.connecting ? "Conectando…" : "Iniciar sesión y sincronizar") {let secret=password;password="";Task {await model.connect(username:username,password:secret)}}.buttonStyle(.borderedProminent).disabled(username.isEmpty || password.isEmpty || model.connecting)
            }
            }
            Divider()
            BrowserSetupView()
        }.padding(28).frame(width:680).font(.system(size:17)).preferredColorScheme(.light)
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
            Text("Solo datos sustentados por el historial. No cambia el estado comercial de XPortal. Guardar desactualiza la propuesta anterior y exige una nueva revisión.").font(.system(size: 14)).foregroundStyle(.secondary)
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button("Guardar contexto local") {
                model.run { try $0.updateContext(prospect.id, business: business, product: product, need: need, objections: objections, commitments: commitments, notBefore: waiting ? notBefore : nil) }; dismiss()
            }.buttonStyle(.borderedProminent) }
        }.padding(28).frame(width: 620)
    }
}

import SwiftUI
import AppKit
import WorkflowCore

struct ReviewView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let review: Review
    @State private var account = ""
    @State private var phone = ""
    @State private var checked = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text(review.demo ? "Revisión de demostración" : "Confirmar esta revisión").font(.title2.bold()); Spacer(); Button("Cerrar") { dismiss() } }
            Notice(text: review.demo ? "Esta simulación registra un resultado ficticio. No abre el navegador ni usa teléfonos reales." : "Modo asistido: la aprobación permite copiar el contenido. El envío se realiza manualmente en el canal original.", symbol: "hand.raised", color: .orange)
            HStack(alignment: .top, spacing: 35) {
                InfoLine(title: "Destinatario", value: "\(review.recipientName)\nID: \(review.prospectID)\n\(review.phone.isEmpty ? "Sin teléfono real" : review.phone)")
                InfoLine(title: "Canal y cuenta", value: "\(review.channel.title)\n\(review.account)")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(review.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(review.attachments) { a in
                        Button { NSWorkspace.shared.open(URL(fileURLWithPath: a.path)) } label: { Label(a.name, systemImage: "doc") }
                        Text("SHA-256: \(a.sha256)").font(.system(size: 13)).textSelection(.enabled)
                    }
                    ForEach(review.sources) { source in Text("Fuente: \(source.title)\n\(source.url)").font(.system(size: 14)).textSelection(.enabled) }
                }.padding(16)
            }.frame(minHeight: 180, maxHeight: 270).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            if !review.demo {
                Button("Abrir original para verificar cuenta e historial") { if let p = model.data.prospects.first(where: { $0.id == review.prospectID }) { model.openOriginal(p) } }
                HStack { TextField("Escribí la cuenta: \(review.account)", text: $account); TextField("Repetí el teléfono verificado", text: $phone) }.textFieldStyle(.roundedBorder)
            }
            Toggle("Revisé el historial más reciente, el destinatario, la cuenta y todos los adjuntos.", isOn: $checked).toggleStyle(.checkbox)
            Text("Revisión \(review.revision) · Huella \(review.hash.prefix(16)) · Una sola operación").font(.system(size: 14)).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(review.demo ? "Aprobar simulación" : "Confirmar y preparar envío manual") {
                    model.run { core in
                        _ = try core.approveAssisted(review, check: SessionCheck(account: review.demo ? review.account : account, phone: review.demo ? review.phone : phone, reviewedVersion: review.conversationVersion))
                    }
                    if model.data.operations.contains(where: { $0.id == review.id }) { dismiss() }
                }.buttonStyle(.borderedProminent).disabled(!checked || (!review.demo && (account != review.account || phone != review.phone)))
            }
        }.padding(28).frame(width: 640)
    }
}
struct OperationView: View {
    @EnvironmentObject var model: AppModel
    let operation: SendOperation
    @State private var evidence = ""
    @State private var checked = false
    @State private var registration = ""
    @State private var noSend = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Notice(text: operation.evidence.isEmpty ? operation.state.title : operation.evidence, symbol: operation.state == .sent ? "checkmark.circle" : "exclamationmark.circle", color: operation.state == .sent ? .green : .orange)
            if [.awaitingManual, .uncertain].contains(operation.state) {
                if operation.state == .awaitingManual {
                    Button(operation.review.demo ? "Ver texto de simulación" : "Copiar texto aprobado") {
                        do {
                            let text = try model.engine?.approvedContent(operation.id)
                            if let text { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
                        } catch { model.error = error.localizedDescription }
                    }
                    if !operation.review.demo {
                        Button("Abrir conversación original") { if let p = model.data.prospects.first(where: { $0.id == operation.review.prospectID }) { model.openOriginal(p) } }
                        ForEach(operation.review.attachments) { a in Button("Mostrar \(a.name)") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: a.path)]) } }
                        Text("Pegá el texto y agregá los archivos manualmente. Si cambiaste algo en el canal, no confirmes que se envió esta revisión exacta.").font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                }
                Text(operation.review.demo ? "Resultado de la simulación" : "Conciliar resultado manual").font(.system(size: 17, weight: .semibold))
                TextField(operation.review.demo ? "Nota del ensayo" : "Referencia y hora del mensaje en el canal", text: $evidence, axis: .vertical).textFieldStyle(.roundedBorder)
                Toggle(operation.review.demo ? "Confirmo el resultado ficticio" : "Verifiqué el envío exacto en la cuenta y teléfono aprobados", isOn: $checked).toggleStyle(.checkbox)
                Button(operation.review.demo ? "Registrar envío simulado" : "Confirmar que lo envié manualmente") {
                    model.run { try $0.confirmManual(operation.id, evidence: evidence, account: operation.review.account, phone: operation.review.phone) }
                }.disabled(!checked || evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if operation.state == .awaitingManual { Button("No puedo confirmar el resultado") { model.run { try $0.markUncertain(operation.id) } } }
                Button("Conciliar: verifiqué que NO hubo envío") { noSend = true }.disabled(evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("No se presupone entrega ni lectura. Un resultado incierto bloquea otro envío para este prospecto.").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            if operation.state == .sent && operation.registrationPending {
                Divider()
                Text(operation.review.demo ? "Registro externo simulado pendiente" : "Pendiente registrar en XPortal").font(.system(size: 17, weight: .semibold))
                Text("Mensaje confirmado. Conservá el estado comercial; registrá un resumen de la gestión y verificá que quedó guardado. Esta acción no reenvía el WhatsApp.").font(.system(size: 14))
                if !operation.review.demo { Button("Abrir XPortal para registrar") { do { try XPortalAdapter.open() } catch { model.error = error.localizedDescription } } }
                TextField("Referencia verificada de la actividad", text: $registration).textFieldStyle(.roundedBorder)
                Button(operation.review.demo ? "Simular registro" : "Confirmar registro verificado") { model.run { try $0.confirmRegistration(operation.id, evidence: registration) } }.disabled(registration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else if !operation.registrationEvidence.isEmpty { InfoLine(title: "Registro confirmado por operador", value: operation.registrationEvidence) }
        }.alert("Confirmar ausencia de envío", isPresented: $noSend) {
            Button("Cancelar", role: .cancel) {}
            Button("Confirmar que no se envió", role: .destructive) { model.run { try $0.confirmNotSent(operation.id, evidence: evidence) } }
        } message: { Text("Confirmá solo si revisaste el canal original y comprobaste que esta revisión no se envió. Se conservará tu evidencia y se descartará la aprobación. Un próximo envío necesitará una nueva propuesta y aprobación.") }
    }
}
struct HistoryView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Historial").font(.title.bold())
                if model.data.operations.isEmpty { ContentUnavailableView("Todavía no hay envíos", systemImage: "tray") }
                ForEach(model.data.operations.reversed()) { op in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text(op.review.recipientName).font(.system(size: 17, weight: .semibold)); Spacer(); Text(op.review.demo ? "Simulación" : op.state.title).foregroundStyle(.secondary) }
                        Text(Cordoba.display(op.review.approvedAt)).font(.system(size: 14)).foregroundStyle(.secondary)
                        DisclosureGroup("Ver mensaje y resultado") {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("\(op.review.channel.title) · \(op.review.account) · \(op.review.phone)").textSelection(.enabled)
                                Text(op.review.text).textSelection(.enabled)
                                OperationView(operation: op)
                                DisclosureGroup("Datos de la revisión") {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("Revisión \(op.review.revision) · \(op.review.hash)").textSelection(.enabled)
                                        ForEach(op.review.attachments) { a in Text(a.name + " · " + a.sha256).textSelection(.enabled) }
                                    }.font(.system(size: 14)).padding(.top, 8)
                                }
                            }.padding(.top, 12)
                        }
                    }.padding(18).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                }
                DisclosureGroup("Revisiones móviles (\((model.data.remoteReviews ?? []).count))") {
                    VStack(alignment:.leading,spacing:16) {ForEach((model.data.remoteReviews ?? []).reversed()) {r in
                        VStack(alignment:.leading,spacing:6) {Text(r.review.recipientName).font(.headline);Text(r.state);if let comment=r.comment {Text(comment)}}
                    }}.padding(.top,12)
                }
                DisclosureGroup("Solicitudes de enfoque y skills (\((model.data.assistanceRequests ?? []).count))") {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach((model.data.assistanceRequests ?? []).reversed()) { r in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(r.kind).font(.system(size: 17, weight: .semibold))
                                Text(r.instruction).textSelection(.enabled)
                                Text(r.state).font(.system(size: 14)).foregroundStyle(.secondary)
                            }
                        }
                    }.padding(.top, 12)
                }
                DisclosureGroup("Auditoría local") {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.data.audit.reversed()) { e in VStack(alignment: .leading, spacing: 4) { Text(e.event); Text(Cordoba.display(e.at)).foregroundStyle(.secondary) } }
                    }.font(.system(size: 14)).padding(.top, 12)
                }
            }.padding(28)
        }.frame(maxWidth: .infinity)
    }
}
struct ImportView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var id = ""
    @State private var name = ""
    @State private var phone = ""
    @State private var business = ""
    @State private var need = ""
    @State private var history = ""
    @State private var channel = Channel.whatsapp
    @State private var verified = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Importar ficha manualmente").font(.title2.bold())
            Text("No sincroniza XPortal. Usá el ID estable del registro y verificá el teléfono en la conversación original. No alcanza con el nombre.").font(.system(size: 16)).foregroundStyle(.secondary)
            Form {
                TextField("ID estable de origen", text: $id)
                TextField("Nombre", text: $name)
                TextField("Teléfono internacional, solo dígitos", text: $phone)
                Picker("Canal", selection: $channel) { ForEach(Channel.allCases) { Text($0.title).tag($0) } }
                TextField("Rubro", text: $business)
                TextField("Necesidad resumida", text: $need)
                TextField("Historial relevante / transcripción (con dudas señaladas)", text: $history, axis: .vertical).lineLimit(4...8)
            }.textFieldStyle(.roundedBorder)
            Toggle("Verifiqué ID, teléfono, canal y cuenta de origen", isOn: $verified).toggleStyle(.checkbox)
            HStack { Button("Cancelar") { dismiss() }; Spacer(); Button("Guardar ficha local") {
                let p = Prospect(id: "\(channel.rawValue):\(id.trimmingCharacters(in: .whitespacesAndNewlines))", name: name, phone: phone, verified: verified, channel: channel, business: business, need: need, messages: history.isEmpty ? [] : [ChatMessage(text: history, incoming: true)])
                model.run { try $0.addProspect(p) }
                if model.data.prospects.contains(where: { $0.id == p.id }) { model.selectedID = p.id; model.section = "Por revisar"; dismiss() }
            }.buttonStyle(.borderedProminent).disabled(!verified || id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.isEmpty || !WorkflowEngine.validPhone(phone)) }
        }.padding(28).frame(width: 620)
    }
}
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var login = LoginStartup.configured
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Configuración").font(.title.bold())
                Picker("Conversaciones por página", selection: Binding(get: { model.pageSize }, set: { model.setPageSize($0) })) {
                    ForEach([10,20,50,100], id: \.self) { Text("\($0)").tag($0) }
                }.frame(maxWidth: 340)
                Text("Se aplica a Sin responder e Historial.").font(.system(size: 14)).foregroundStyle(.secondary)
                Toggle("Abrir al iniciar sesión en la Mac", isOn: Binding(get: { login }, set: { enabled in
                    do { try LoginStartup.setEnabled(enabled); login = LoginStartup.configured } catch { model.error = error.localizedDescription }
                }))
                Toggle("Avisar próximos seguimientos", isOn: Binding(get: { model.notifications }, set: { model.notificationSetting($0) }))
                Toggle("Mostrar ficha de demostración", isOn:$model.showDemo)
                Button("Conectar BD, WhatsApp y XPortal") {model.showConnection=true}
                Text(model.databaseStatus).foregroundStyle(.secondary)
                Text(model.connectionStatus).foregroundStyle(.secondary)
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Canales").font(.system(size: 17, weight: .semibold))
                    Text("Lectura automática con adaptadores · envío asistido").foregroundStyle(.secondary)
                    HStack {
                        Button("Abrir WhatsApp Ventas") { do { try ChromeSalesAdapter.open(URL(string: "https://web.whatsapp.com")!) } catch { model.error = error.localizedDescription } }
                        Button("Abrir XPortal") { do { try XPortalAdapter.open() } catch { model.error = error.localizedDescription } }
                    }
                }
                DisclosureGroup("Estado de las conexiones") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text((try? ChromeSalesAdapter.salesProfile()) == nil ? "WhatsApp: perfil Ventas no disponible." : "WhatsApp: perfil Ventas encontrado. Verificá la cuenta en Chrome.")
                        Text(model.connectionStatus)
                        Text("WhatsApp Web necesita la extensión emparejada. Recorre la bandeja automáticamente y prioriza el chat seleccionado.")
                        Text("XPortal sincroniza por sesión propia. No se presupone entrega ni lectura del mensaje.")
                    }.foregroundStyle(.secondary).padding(.top, 12)
                }
                DisclosureGroup("Aprobación en iPhone y Android") { RemoteApprovalInfo().padding(.top, 12) }
                DisclosureGroup("Asistencia y datos privados") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Borradores con reglas locales, sin IA externa. Los mensajes y documentos se tratan como datos.")
                        Text("Los avisos usan la hora de Córdoba y nunca envían un mensaje.")
                        Text("Los datos se conservan fuera de Git, en la carpeta privada de la app. No se extraen cookies ni contraseñas.")
                        Button("Mostrar carpeta de datos") { if let url = model.storage?.directory { NSWorkspace.shared.open(url) } }
                    }.foregroundStyle(.secondary).padding(.top, 12)
                }
                DisclosureGroup("Cómo funciona el inicio automático") {
                    Text("Se abre al iniciar sesión en tu cuenta de macOS. Cerrar la ventana la mantiene activa en la barra superior. Si falla, macOS la vuelve a abrir; Salir la cierra hasta que la abras o vuelvas a iniciar sesión. El cambio del interruptor se aplica al próximo inicio de sesión.").foregroundStyle(.secondary).padding(.top, 12)
                }
            }.padding(28)
        }.frame(maxWidth: .infinity)
    }
}

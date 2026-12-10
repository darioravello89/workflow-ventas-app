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
                        Text("SHA-256: \(a.sha256)").font(.caption2).textSelection(.enabled)
                    }
                    ForEach(review.sources) { source in Text("Fuente: \(source.title)\n\(source.url)").font(.caption).textSelection(.enabled) }
                }.padding(16)
            }.frame(minHeight: 180, maxHeight: 270).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            if !review.demo {
                Button("Abrir original para verificar cuenta e historial") { if let p = model.data.prospects.first(where: { $0.id == review.prospectID }) { model.openOriginal(p) } }
                HStack { TextField("Escribí la cuenta: \(review.account)", text: $account); TextField("Repetí el teléfono verificado", text: $phone) }.textFieldStyle(.roundedBorder)
            }
            Toggle("Revisé el historial más reciente, el destinatario, la cuenta y todos los adjuntos.", isOn: $checked).toggleStyle(.checkbox)
            Text("Revisión \(review.revision) · Huella \(review.hash.prefix(16)) · Una sola operación").font(.caption).foregroundStyle(.secondary)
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
                        Text("Pegá el texto y agregá los archivos manualmente. Si cambiaste algo en el canal, no confirmes que se envió esta revisión exacta.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(operation.review.demo ? "Resultado de la simulación" : "Conciliar resultado manual").font(.headline)
                TextField(operation.review.demo ? "Nota del ensayo" : "Referencia y hora del mensaje en el canal", text: $evidence, axis: .vertical).textFieldStyle(.roundedBorder)
                Toggle(operation.review.demo ? "Confirmo el resultado ficticio" : "Verifiqué el envío exacto en la cuenta y teléfono aprobados", isOn: $checked).toggleStyle(.checkbox)
                Button(operation.review.demo ? "Registrar envío simulado" : "Confirmar que lo envié manualmente") {
                    model.run { try $0.confirmManual(operation.id, evidence: evidence, account: operation.review.account, phone: operation.review.phone) }
                }.disabled(!checked || evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if operation.state == .awaitingManual { Button("No puedo confirmar el resultado") { model.run { try $0.markUncertain(operation.id) } } }
                Button("Conciliar: verifiqué que NO hubo envío") { noSend = true }.disabled(evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("No se presupone entrega ni lectura. Un resultado incierto bloquea otro envío para este prospecto.").font(.caption).foregroundStyle(.secondary)
            }
            if operation.state == .sent && operation.registrationPending {
                Divider()
                Text(operation.review.demo ? "Registro externo simulado pendiente" : "Pendiente registrar en XPortal").font(.headline)
                Text("Mensaje confirmado. Conservá el estado comercial; registrá un resumen de la gestión y verificá que quedó guardado. Esta acción no reenvía el WhatsApp.").font(.caption)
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
            VStack(alignment: .leading, spacing: 20) {
                Text("Envíos e historial").font(.largeTitle.bold())
                Text("Cada resultado conserva su revisión aprobada. Los resultados simulados están identificados.").foregroundStyle(.secondary)
                if model.data.operations.isEmpty { ContentUnavailableView("Todavía no hay envíos", systemImage: "tray", description: Text("Aprobá una revisión para empezar el recorrido asistido.")) }
                ForEach(model.data.operations.reversed()) { op in
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack { Text(op.review.recipientName).font(.headline); if op.review.demo { Text("SIMULACIÓN").foregroundStyle(.orange).font(.caption.bold()) }; Spacer(); Text(op.state.title).font(.headline) }
                            Text("\(op.review.channel.title) · \(op.review.account) · \(op.review.phone) · R\(op.review.revision)").font(.caption).textSelection(.enabled)
                            Text("Aprobada: \(Cordoba.display(op.review.approvedAt))").font(.caption).foregroundStyle(.secondary)
                            Text(op.review.text).textSelection(.enabled)
                            ForEach(op.review.attachments) { a in Text("Adjunto: \(a.name) · SHA-256 \(a.sha256)").font(.caption2).textSelection(.enabled) }
                            Text("Huella: \(op.review.hash)").font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                            OperationView(operation: op)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }
                }
                Divider(); Text("Auditoría local").font(.title2.bold())
                ForEach(model.data.audit.reversed()) { event in
                    HStack(alignment: .top) { Text(Cordoba.display(event.at)).frame(width: 180, alignment: .leading).foregroundStyle(.secondary); Text(event.event) }.font(.caption)
                }
            }.padding(30)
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
            Text("No sincroniza XPortal. Usá el ID estable del registro y verificá el teléfono en la conversación original. No alcanza con el nombre.").font(.callout).foregroundStyle(.secondary)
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
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Integraciones y configuración").font(.largeTitle.bold())
                Notice(text: "No hay sesiones de Codex dentro de esta app. Los canales funcionan en modo asistido y requieren tu intervención.", symbol: "info.circle", color: .orange)
                GroupBox("WhatsApp Web · perfil Ventas") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text((try? ChromeSalesAdapter.salesProfile()) == nil ? "Perfil Ventas no disponible o ambiguo" : "Perfil Ventas detectado por nombre · cuenta de WhatsApp sin verificar")
                        capability("Lectura", "Manual: pegá el historial relevante")
                        capability("Borradores", "Reglas locales + edición")
                        capability("Envío", "Manual, con revisión previa")
                        capability("Resultado", "Confirmación manual; sin entrega ni lectura")
                        Button("Abrir WhatsApp en Ventas") { do { try ChromeSalesAdapter.open(URL(string: "https://web.whatsapp.com")!) } catch { model.error = error.localizedDescription } }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                GroupBox("XPortal · cuenta vendedor") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Autenticación de Ventas pendiente · API no verificada")
                        capability("Lectura", "Importación manual; sin sincronización")
                        capability("Borradores", "Preparación local")
                        capability("Envío y registro", "Manual en XPortal; seleccionar ID y verificar vendedor")
                        capability("Resultado", "Confirmación manual del operador")
                        Button("Abrir XPortal") { do { try XPortalAdapter.open() } catch { model.error = error.localizedDescription } }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                GroupBox("Asistencia comercial") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Generador local con reglas. Sin IA externa configurada.")
                        Text("No genera precios ni condiciones, no lee audios automáticamente y no recomienda enlaces que no hayas verificado. Los documentos y mensajes se tratan como datos.").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                Toggle("Notificar seguimientos futuros en esta Mac", isOn: Binding(get: { model.notifications }, set: { model.notificationSetting($0) }))
                Text("Los avisos solo abren un pendiente para revisar. No envían mensajes. La fecha se interpreta en America/Argentina/Cordoba.").font(.caption).foregroundStyle(.secondary)
                Divider()
                Text("Almacenamiento privado").font(.headline)
                Text("~/Library/Application Support/Workflow Ventas\nBorradores, revisiones, archivos y auditoría locales. Nada de esto se guarda en Git.").font(.callout).textSelection(.enabled)
                Button("Mostrar carpeta de datos") { if let url = model.storage?.directory { NSWorkspace.shared.open(url) } }
                Text("No se extraen cookies ni contraseñas. No se necesita una clave de IA. El adaptador de Llavero está preparado para futuras credenciales explícitas.").font(.caption).foregroundStyle(.secondary)
            }.padding(28)
        }.frame(maxWidth: .infinity)
    }
    func capability(_ title: String, _ value: String) -> some View { HStack(alignment: .top) { Text(title).font(.caption.bold()).frame(width: 95, alignment: .leading); Text(value).font(.caption).foregroundStyle(.secondary) } }
}

import SwiftUI
import AppKit
import WorkflowCore

struct DatabaseConnectionView: View {
    @EnvironmentObject var model: AppModel
    @State private var host = "77.37.41.201"
    @State private var port = "3306"
    @State private var password = ""
    @State private var ca = ""
    @State private var useTunnel = true
    @State private var busy = false
    @State private var message = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Base de datos · vendedor").font(.headline)
            Text(model.databaseStatus).foregroundStyle(.secondary)
            if model.databaseConfigured {
                Text(model.databaseSaved ? "Contraseña guardada en el Llavero de esta Mac." : "Conexión activa solo en esta sesión. Al volver a abrir la app tendrás que ingresar la contraseña de la BD.").font(.system(size: 14)).foregroundStyle(.secondary)
                HStack {
                    Button("Actualizar fichas") { Task { await model.syncDatabase() } }.disabled(model.databaseBusy)
                    Button("Desconectar BD") { do { try model.disconnectDatabase() } catch { message = error.localizedDescription } }.disabled(model.databaseBusy)
                }
            } else {
                TextField("Servidor", text: $host).textFieldStyle(.roundedBorder)
                HStack { Text("Puerto"); TextField("3306", text: $port).textFieldStyle(.roundedBorder).frame(width: 90); Spacer(); Text("Usuario: vendedor · Base: xsoft") }
                SecureField("Contraseña del usuario de BD vendedor", text: $password).textFieldStyle(.roundedBorder)
                Toggle("Usar túnel SSH cifrado de esta Mac", isOn: $useTunnel)
                DisclosureGroup("Certificado y alcance") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(useTunnel ? "La Mac verifica el servidor y abre el túnel autorizado. La BD recibe la conexión localmente; no necesita acceso desde cualquier IP. Lee las últimas 100 fichas de vendedor." : "Conexión TLS verificada. La cuenta de BD debe permitir el acceso desde esta Mac. Lee las últimas 100 fichas asignadas a vendedor.")
                        Button(ca.isEmpty ? "Seleccionar certificado CA (si corresponde)" : "Certificado CA seleccionado") {
                            let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
                            if panel.runModal() == .OK { ca = panel.url?.path ?? "" }
                        }
                    }.font(.system(size: 14)).foregroundStyle(.secondary).padding(.top, 10)
                }
                Button(busy ? "Comprobando conexión…" : "Conectar con la BD") {
                    guard let number = Int(port) else { message = "Revisá el puerto."; return }
                    let credentials = DatabaseCredentials(host: host.trimmingCharacters(in: .whitespacesAndNewlines), port: number, password: password, certificateAuthority: ca, useManagedTunnel: useTunnel)
                    busy = true; message = ""
                    Task {
                        defer { busy = false }
                        do { try await model.connectDatabase(credentials); password = ""; message = model.databaseSaved ? "Conexión verificada y guardada en el Llavero." : "Conexión verificada. Se conserva solo mientras esta app esté abierta." }
                        catch { message = error.localizedDescription }
                    }
                }.buttonStyle(.borderedProminent).disabled(busy || model.databaseBusy || password.isEmpty)
            }
            if !message.isEmpty { Text(message).font(.system(size: 15)).textSelection(.enabled) }
        }.onAppear { if let saved = model.databaseCredentials { host = saved.host; port = String(saved.port); ca = saved.certificateAuthority; useTunnel = saved.useManagedTunnel == true } }
    }
}

struct DatabaseRegistrationView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let prospect: Prospect
    @State private var name: String
    @State private var businesses: [DatabaseBusiness] = []
    @State private var businessID = 0
    @State private var busy = false
    @State private var message = ""
    init(prospect: Prospect) { self.prospect = prospect; _name = State(initialValue: prospect.name == prospect.phone ? "" : prospect.name) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Registrar prospecto en XPortal").font(.title2.bold())
            Text(prospect.phone).foregroundStyle(.secondary)
            TextField("Nombre del contacto", text: $name).textFieldStyle(.roundedBorder)
            Picker("Rubro", selection: $businessID) {
                Text("Seleccionar rubro").tag(0)
                ForEach(businesses) { Text($0.name).tag($0.id) }
            }
            Text("Se comprobará si ya existe el teléfono. Las fichas existentes se conservan; las coincidencias ambiguas requieren revisión.").font(.system(size: 14)).foregroundStyle(.secondary)
            if !message.isEmpty { Text(message).foregroundStyle(.red) }
            HStack {
                Button("Cancelar") { dismiss() }.disabled(busy); Spacer()
                Button(busy ? "Registrando…" : "Guardar en la BD") {
                    guard let business = businesses.first(where: { $0.id == businessID }) else { return }
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await model.registerDatabase(prospect, name: name, business: business); dismiss() }
                        catch { message = error.localizedDescription }
                    }
                }.buttonStyle(.borderedProminent).disabled(busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || businessID == 0 || model.databaseBusy)
            }
        }.font(.system(size: 17)).padding(28).frame(width: 560)
        .task {
            guard let credentials = model.databaseCredentials else { message = "Conectá primero la base de datos."; return }
            do { businesses = try await model.database.businesses(credentials) } catch { message = error.localizedDescription }
        }
    }
}

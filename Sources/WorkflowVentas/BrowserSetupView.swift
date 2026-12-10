import SwiftUI
import WorkflowCore

struct BrowserSetupView:View {
    @EnvironmentObject var model:AppModel
    @State private var code=""
    @State private var detail=false
    private var paired:Bool {
        guard let url=model.storage?.directory.appendingPathComponent("browser-binding.json"),let bytes=try? Data(contentsOf:url),let data=try? JSONSerialization.jsonObject(with:bytes)as?[String:Any] else{return false}
        return data["profile"]as?String=="Ventas" && data["instanceId"]is String
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("WhatsApp Web · perfil Ventas").font(.headline)
            Text(paired ? "Extensión emparejada con Ventas" : "Extensión de lectura pendiente de instalar y vincular").foregroundStyle(.secondary)
            DisclosureGroup("Configurar lectura automática",isExpanded:$detail) {
                VStack(alignment:.leading,spacing:12) {
                    Text("Instalá la extensión incluida solo en el perfil Ventas. Lee la conversación abierta; no recorre chats ni envía mensajes.")
                    Button("Mostrar carpeta de la extensión") {
                        if let resources=Bundle.main.resourceURL {NSWorkspace.shared.open(resources.appendingPathComponent("BrowserExtension"))}
                    }
                    Button("Generar código de vínculo") {
                        guard let root=model.storage?.directory else{return}
                        do {
                            code=UUID().uuidString
                            let value:[String:Any]=["codeHash":digest(Data(code.utf8)),"expiresAt":Date().addingTimeInterval(300).timeIntervalSince1970]
                            let url=root.appendingPathComponent("browser-binding.json")
                            try JSONSerialization.data(withJSONObject:value).write(to:url,options:.atomic)
                            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
                        }catch{model.error=error.localizedDescription}
                    }
                    if !code.isEmpty {Text(code).font(.system(size:17,design:.monospaced)).textSelection(.enabled);Text("Pegalo en Configurar de la extensión. Vence en 5 minutos.").font(.system(size:14))}
                    Text("Chrome pide que habilites la extensión una vez. El perfil y la cuenta deben ser los comerciales; nunca Cobros.").font(.system(size:14)).foregroundStyle(.secondary)
                }.padding(.top,10)
            }
        }
    }
}

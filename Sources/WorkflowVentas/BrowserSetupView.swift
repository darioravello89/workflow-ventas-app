import SwiftUI
import WorkflowCore

struct BrowserSetupView:View {
    @EnvironmentObject var model:AppModel
    @State private var code=""
    @State private var detail=false
    @State private var reading=true
    @State private var readerStatus="Esperando la extensión"
    private var paired:Bool {
        guard let url=model.storage?.directory.appendingPathComponent("browser-binding.json"),let bytes=try? Data(contentsOf:url),let data=try? JSONSerialization.jsonObject(with:bytes)as?[String:Any] else{return false}
        return data["profile"]as?String=="Ventas" && data["instanceId"]is String
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("WhatsApp Web · perfil Ventas").font(.headline)
            Text(paired ? "Extensión emparejada con Ventas" : "Extensión de lectura pendiente de instalar y vincular").foregroundStyle(.secondary)
            if paired {
                Toggle("Revisar conversaciones automáticamente",isOn:Binding(get:{reading},set:{value in
                    guard let url=model.storage?.directory.appendingPathComponent("browser-binding.json") else{return}
                    do {
                        var binding=try JSONSerialization.jsonObject(with:Data(contentsOf:url))as?[String:Any] ?? [:]
                        binding["autoReadPending"]=value
                        try JSONSerialization.data(withJSONObject:binding).write(to:url,options:.atomic)
                        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
                        reading=value
                    }catch{model.error=error.localizedDescription}
                }))
                Text(readerStatus).font(.system(size:15)).foregroundStyle(.secondary)
            }
            DisclosureGroup("Configurar lectura automática",isExpanded:$detail) {
                VStack(alignment:.leading,spacing:12) {
                    Text("La extensión revisa la bandeja de WhatsApp Ventas por lotes, verifica el teléfono y guarda las conversaciones en esta Mac. Se pausa durante una interacción y por 30 segundos después, o si hay un borrador escrito. Abrir chats puede marcarlos como leídos. No envía mensajes por su cuenta. El botón Enviar aprueba únicamente el texto y destinatario visibles.")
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
        }.task {
            while !Task.isCancelled {
                if let root=model.storage?.directory {
                    if let bytes=try? Data(contentsOf:root.appendingPathComponent("browser-binding.json")),let binding=try? JSONSerialization.jsonObject(with:bytes)as?[String:Any] {reading=binding["autoReadPending"]as?Bool ?? true}
                    if let bytes=try? Data(contentsOf:root.appendingPathComponent("browser-reader-status.json")),let status=try? JSONSerialization.jsonObject(with:bytes)as?[String:Any],let state=status["state"]as?String,let at=status["at"]as?Double,Date().timeIntervalSince1970-at<45 {
                        readerStatus=state + " · " + String(status["observed"]as?Int ?? 0) + " chats detectados"
                    }else{readerStatus="Esperando WhatsApp Ventas abierto en Chrome"}
                }
                try? await Task.sleep(nanoseconds:5_000_000_000)
            }
        }
    }
}

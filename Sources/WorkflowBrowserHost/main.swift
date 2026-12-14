import Foundation
import CryptoKit
import Darwin
import WorkflowCore

let root=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Workflow Ventas")
let bundle=URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let idFile=bundle.appendingPathComponent("Resources/BrowserExtension/extension-id.txt")
let extensionID=(try? String(contentsOf:idFile).trimmingCharacters(in:.whitespacesAndNewlines)) ?? ""
let origin=CommandLine.arguments.dropFirst().first ?? ""
func hash(_ bytes:Data)->String{SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined()}
func exact(_ count:Int)->Data? {var result=Data();while result.count<count {guard let bytes=try? FileHandle.standardInput.read(upToCount:count-result.count),!bytes.isEmpty else{return nil};result.append(bytes)};return result}
func reply(_ value:[String:Any]) {guard let data=try? JSONSerialization.data(withJSONObject:value)else{return};var length=UInt32(data.count).littleEndian;var packet=Data(bytes:&length,count:4);packet.append(data);try? FileHandle.standardOutput.write(contentsOf:packet)}
guard extensionID.count==32,origin=="chrome-extension://\(extensionID)/" else{reply(["ok":false,"message":"Extensión no autorizada."]);exit(1)}
while let header=exact(4) {
    let size=Int(UInt32(littleEndian:header.withUnsafeBytes{$0.loadUnaligned(as:UInt32.self)}))
    guard size>0,size<=800_000,let bytes=exact(size)else{exit(1)}
    do {
        guard let message=try JSONSerialization.jsonObject(with:bytes)as?[String:Any],let instance=message["instanceId"]as?String,UUID(uuidString:instance) != nil else{throw NSError(domain:"invalid",code:1)}
        let bindingURL=root.appendingPathComponent("browser-binding.json")
        guard let bindingBytes=try? Data(contentsOf:bindingURL),var binding=try JSONSerialization.jsonObject(with:bindingBytes)as?[String:Any]else{throw NSError(domain:"pair",code:1)}
        if message["type"]as?String=="pair" {
            guard message["profile"]as?String=="Ventas",let code=message["code"]as?String,code.count>=16,
                  binding["codeHash"]as?String==hash(Data(code.utf8)),let expires=binding["expiresAt"]as?Double,expires>Date().timeIntervalSince1970 else{throw NSError(domain:"pair",code:2)}
            binding.removeValue(forKey:"codeHash");binding["instanceId"]=instance;binding["profile"]="Ventas"
            try JSONSerialization.data(withJSONObject:binding).write(to:bindingURL,options:.atomic)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:bindingURL.path)
            reply(["ok":true]);continue
        }
        guard binding["profile"]as?String=="Ventas",binding["instanceId"]as?String==instance else{throw NSError(domain:"binding",code:3)}
        if message["type"]as?String=="send-result", let result = message["result"]as?[String:Any] {
            let receipt = try JSONDecoder().decode(BrowserSendReceipt.self, from: JSONSerialization.data(withJSONObject: result))
            try BrowserSendBroker(root: root).record(receipt, instance: instance)
            reply(["ok": true]); continue
        }
        if message["type"]as?String=="reader-status" {
            var control:[String:Any]=["ok":true,"enabled":binding["autoReadPending"]as?Bool ?? true]
            if let data=try? Data(contentsOf:root.appendingPathComponent("browser-reader-focus.json")),
               let focus=try? JSONSerialization.jsonObject(with:data)as?[String:Any],let phone=focus["phone"]as?String,
               phone.range(of:"^[0-9]{8,15}$",options:.regularExpression) != nil,
               let expires=focus["expiresAt"]as?Double,expires>Date().timeIntervalSince1970,expires<Date().addingTimeInterval(60).timeIntervalSince1970 {
                control["focusPhone"]=phone
            }
            reply(control);continue
        }
        if message["type"]as?String=="reader-progress" {
            guard let progress=message["progress"]as?[String:Any],let state=progress["state"]as?String,state.count<=120,
                  let pending=progress["pending"]as?Int,(0...2000).contains(pending),let observed=progress["observed"]as?Int,(0...2000).contains(observed)else{throw NSError(domain:"progress",code:4)}
            let status:[String:Any]=["state":state,"pending":pending,"observed":observed,"at":Date().timeIntervalSince1970]
            let target=root.appendingPathComponent("browser-reader-status.json")
            try JSONSerialization.data(withJSONObject:status).write(to:target,options:.atomic)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:target.path)
            reply(["ok":true]);continue
        }
        guard message["type"]as?String=="snapshot",
              let snap=message["snapshot"]as?[String:Any],let phone=snap["phone"]as?String,phone.range(of:"^[0-9]{8,15}$",options:.regularExpression) != nil,
              let messages=snap["messages"]as?[[String:Any]],!messages.isEmpty,messages.count<=100,
              let observed=snap["observedAt"]as?String,let at=ISO8601DateFormatter.fractional.date(from:observed),abs(at.timeIntervalSinceNow)<90 else{throw NSError(domain:"binding",code:3)}
        guard messages.allSatisfy({($0["id"]as?String)?.isEmpty==false && (($0["text"]as?String)?.count ?? 10001) <= 10000 && $0["incoming"]is Bool && $0["date"]is String})else{throw NSError(domain:"snapshot",code:4)}
        let source="wa:"+hash(Data(phone.utf8))
        let revision=hash(try JSONSerialization.data(withJSONObject:["phone":phone,"messages":messages],options:[.sortedKeys]))
        let input:[String:Any]=["id":source,"name":String((snap["name"]as?String ?? phone).prefix(150)),"phone":phone,"channel":"whatsapp","account":"Ventas","messages":messages,"sourceRevision":revision,"observedAt":observed,"historyTruncated":true]
        let inbox=root.appendingPathComponent("browser-inbox")
        try FileManager.default.createDirectory(at:inbox,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let target=inbox.appendingPathComponent(hash(Data(source.utf8))+".json")
        try JSONSerialization.data(withJSONObject:input,options:[.sortedKeys]).write(to:target,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:target.path)
        let broker = BrowserSendBroker(root: root)
        try broker.observe(instance: instance, phone: phone, sourceRevision: revision, sendAdapter: message["sendAdapter"]as?Int == 1)
        if message["sendAdapter"]as?Int == 1, let command = try broker.claim(instance: instance, phone: phone, sourceRevision: revision) {
            reply(["ok": true, "send": try JSONSerialization.jsonObject(with: JSONEncoder().encode(command))])
        } else { reply(["ok":true]) }
    }catch{reply(["ok":false,"message":"Verificá el código de emparejamiento, el perfil y la identidad del chat."])}
}
extension ISO8601DateFormatter {static var fractional:ISO8601DateFormatter{let f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime,.withFractionalSeconds];return f}}

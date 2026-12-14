import Foundation
import AppKit
import Security
import LocalAuthentication
import WorkflowCore

/// Reads only profile display-name metadata. Never opens cookie/password databases.
struct ChromeSalesAdapter {
    struct Profile { let directory: String; let name: String }
    static func salesProfile() throws -> Profile {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Google/Chrome/Local State")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let profiles = (root?["profile"] as? [String: Any])?["info_cache"] as? [String: [String: Any]] ?? [:]
        let matches = profiles.compactMap { key, value -> Profile? in
            guard let name = value["name"] as? String, name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) == "ventas",
                  key.range(of: "^(Default|Profile [0-9]+)$", options: .regularExpression) != nil else { return nil }
            return Profile(directory: key, name: name)
        }
        guard matches.count == 1, let match = matches.first else { throw WorkflowError.blocked("No se encontró un único perfil de Chrome llamado Ventas. Crealo o corregí su nombre en Chrome.") }
        return match
    }
    static func open(_ url: URL) throws {
        guard url.scheme == "https", ["web.whatsapp.com", "xsoft-sistemas.com"].contains(url.host ?? "") else { throw WorkflowError.blocked("Destino no autorizado para este adaptador.") }
        let profile = try salesProfile()
        guard let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") else { throw WorkflowError.blocked("Google Chrome no está instalado.") }
        // Fixed executable + argument array, no shell or browser developer permissions.
        let executable = chrome.appendingPathComponent("Contents/MacOS/Google Chrome")
        let process = Process(); process.executableURL = executable
        process.arguments = ["--profile-directory=\(profile.directory)", url.absoluteString]
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        try process.run()
    }
    static func conversation(phone: String) throws {
        guard WorkflowEngine.validPhone(phone) else { throw WorkflowError.blocked("Teléfono internacional inválido.") }
        var c = URLComponents(string: "https://web.whatsapp.com/send")!
        c.queryItems = [URLQueryItem(name: "phone", value: phone)]
        // Text is intentionally copied only after review; URL does not transmit draft content.
        try open(c.url!)
    }
}
struct XPortalAdapter {
    static let prospects = URL(string: "https://xsoft-sistemas.com/comerciales/prospectos")!
    static func open() throws { try ChromeSalesAdapter.open(prospects) }
    // No verified Sales API, authentication or stable conversation deep-link contract.
    // The operator selects stable ID and verifies vendedor in the portal UI.
}
enum KeychainVault {
    private static func context() -> LAContext { let context = LAContext(); context.interactionNotAllowed = true; return context }
    static func read(service: String) throws -> String? {
        let key:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.xsoft.workflow-ventas",kSecAttrAccount as String:service,kSecReturnData as String:true,kSecMatchLimit as String:kSecMatchLimitOne,kSecUseAuthenticationContext as String:context()]
        var result:CFTypeRef?
        let status=SecItemCopyMatching(key as CFDictionary,&result)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess,let data=result as? Data else{throw WorkflowError.blocked("No se pudo recuperar la sesión del Llavero.")}
        return String(data:data,encoding:.utf8)
    }
    static func remove(service:String) throws {
        let key:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.xsoft.workflow-ventas",kSecAttrAccount as String:service,kSecUseAuthenticationContext as String:context()]
        let status=SecItemDelete(key as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else{throw WorkflowError.blocked("No se pudo cerrar la sesión guardada.")}
    }
    static func save(_ value: String, service: String) throws {
        let key: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.xsoft.workflow-ventas", kSecAttrAccount as String: service, kSecUseAuthenticationContext as String: context()]
        let data: [String: Any] = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(key as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            var item = key; item.merge(data) { _, new in new }; item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw WorkflowError.blocked("No se pudo guardar en el Llavero.") }; return
        }
        guard status == errSecSuccess else { throw WorkflowError.blocked("El Llavero rechazó la actualización.") }
    }
}

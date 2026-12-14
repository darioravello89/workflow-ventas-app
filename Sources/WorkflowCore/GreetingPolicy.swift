import Foundation

public enum GreetingPolicy {
    public static func greeting(for name: String) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholders = ["sin nombre", "sin identificar", "contacto", "prospecto", "desconocido", "nuevo contacto", "sin datos", "nombre pendiente"]
        guard !name.isEmpty, name.count <= 80, name.contains(where: { $0.isLetter }),
              !name.contains(where: { $0.isNumber || $0.isNewline }), !name.contains("{"), !name.contains("}"),
              !placeholders.contains(name.lowercased()) else { return "Hola!" }
        return "Hola \(name)!"
    }
    private static let expression = try! NSRegularExpression(pattern: #"\bHola[\s,]+(?:\+?[0-9][0-9\p{Zs}().-]{6,}|\{(?:telefono|teléfono|numero de telefono|número de teléfono)\})[!?,:]?"#, options: [.caseInsensitive])
    public static func containsPhoneGreeting(_ text: String) -> Bool {
        expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
    public static func sanitize(_ text: String) -> String {
        expression.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "Hola!")
    }
}

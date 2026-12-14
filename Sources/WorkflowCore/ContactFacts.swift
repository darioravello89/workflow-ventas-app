import Foundation

/// Extracts only explicit self-reported minimum fields. No inferred personal identities.
public struct ContactFacts {
    public var name: String?
    public var business: String?
    public init(_ prospect: Prospect) {
        let namePattern = #"\b(?:me llamo|mi nombre es|soy)\s+([\p{L}]+(?:[ \t]+[\p{L}]+){0,2}?)(?=\s*(?:[,\.\n!?]|$|(?:y\s+)?tengo\b|(?:y\s+)?necesito\b|de\b|del\b))"#
        let regex=try! NSRegularExpression(pattern:namePattern,options:.caseInsensitive)
        let forbidden:Set<String>=["cliente","usuario","vendedor","dueño","dueno","propietario","de","del","el","la","un","una","tengo","necesito","y","interesado","minimarket","almacen","almacén","kiosco","comerciante"]
        for (index, message) in prospect.messages.enumerated() where message.incoming {
            let text = message.text
            if let m=regex.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),let r=Range(m.range(at:1),in:text) {
                let candidate=String(text[r]).trimmingCharacters(in:.whitespacesAndNewlines)
                if !candidate.split(separator:" ").contains(where:{forbidden.contains($0.lowercased())})&&candidate.count<=60 {name=candidate}
            }
            let normalized=text.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"es_AR"))
            if ["no tengo", "no tenemos", "no es un", "no es una"].contains(where:normalized.contains){continue}
            let businesses = [("mini[ \t-]*market|mini[ \t-]*mercado", "Minimarket"), ("almacen","Almacén"),("kiosco","Kiosco"),("maxikiosco","Maxikiosco"),("ferreteria","Ferretería"),("carniceria","Carnicería"),("verduleria","Verdulería"),("ropa","Indumentaria"),("cafeteria","Cafetería"),("restaurante","Restaurante"),("heladeria","Heladería")]
            for (word,label) in businesses {
                let previous = index > 0 ? prospect.messages[index - 1] : nil
                let askedBusiness = previous.map { !$0.incoming && ["que negocio", "tu rubro", "que rubro"].contains(where: Self.normalized($0.text).contains) } ?? false
                if askedBusiness && normalized.range(of: "^(?:un|una)?\\s*(?:" + word + ")[.!]?$", options: .regularExpression) != nil { business = label }
                if normalized.range(of:"\\b(?:tengo|tenemos|es|abro|abrimos|abrir)\\s+(?:un|una|el|la)?\\s*(?:"+word+")\\b",options:.regularExpression) != nil {business=label}
            }
        }
    }
    private static func normalized(_ value: String) -> String { value.folding(options: [.diacriticInsensitive,.caseInsensitive], locale: Locale(identifier: "es_AR")) }
    public func businessID(in catalog: [DatabaseBusiness]) -> Int? {
        guard let business else{return nil}
        if let exact=catalog.first(where:{$0.name.compare(business,options:[.caseInsensitive,.diacriticInsensitive]) == .orderedSame}) {return exact.id}
        let retail=["Minimarket","Almacén","Kiosco","Maxikiosco","Ferretería","Carnicería","Verdulería","Indumentaria"]
        return retail.contains(business) ? catalog.first(where:{$0.name.compare("Comercio",options:[.caseInsensitive,.diacriticInsensitive]) == .orderedSame})?.id : nil
    }
}

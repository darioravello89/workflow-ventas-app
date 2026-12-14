import Foundation

/// Extracts only explicit self-reported minimum fields. No inferred personal identities.
public struct ContactFacts {
    public var name: String?
    public var business: String?
    public init(_ prospect: Prospect) {
        let texts=prospect.messages.filter(\.incoming).map(\.text)
        let namePattern = #"\b(?:me llamo|mi nombre es|soy)\s+([\p{L}]+(?:[ \t]+[\p{L}]+){0,2}?)(?=\s*(?:[,\.\n!?]|$|(?:y\s+)?tengo\b|(?:y\s+)?necesito\b|de\b|del\b))"#
        let regex=try! NSRegularExpression(pattern:namePattern,options:.caseInsensitive)
        let forbidden:Set<String>=["cliente","usuario","vendedor","dueño","dueno","propietario","de","del","el","la","un","una","tengo","necesito","y","interesado"]
        for text in texts {
            if let m=regex.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),let r=Range(m.range(at:1),in:text) {
                let candidate=String(text[r]).trimmingCharacters(in:.whitespacesAndNewlines)
                if !candidate.split(separator:" ").contains(where:{forbidden.contains($0.lowercased())})&&candidate.count<=60 {name=candidate}
            }
            let normalized=text.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"es_AR"))
            if ["no tengo", "no tenemos", "no es un", "no es una"].contains(where:normalized.contains){continue}
            for (word,label) in [("almacen","Almacén"),("kiosco","Kiosco"),("maxikiosco","Maxikiosco"),("ferreteria","Ferretería"),("carniceria","Carnicería"),("verduleria","Verdulería"),("ropa","Indumentaria"),("cafeteria","Cafetería"),("restaurante","Restaurante"),("heladeria","Heladería")] {
                if normalized.range(of:"\\b(?:tengo|tenemos|es|abro|abrir)\\s+(?:un|una|el|la)?\\s*"+word+"\\b",options:.regularExpression) != nil {business=label}
            }
        }
    }
    public func businessID(in catalog: [DatabaseBusiness]) -> Int? {
        guard let business else{return nil}
        if let exact=catalog.first(where:{$0.name.compare(business,options:[.caseInsensitive,.diacriticInsensitive]) == .orderedSame}) {return exact.id}
        let retail=["Almacén","Kiosco","Maxikiosco","Ferretería","Carnicería","Verdulería","Indumentaria"]
        return retail.contains(business) ? catalog.first(where:{$0.name.compare("Comercio",options:[.caseInsensitive,.diacriticInsensitive]) == .orderedSame})?.id : nil
    }
}

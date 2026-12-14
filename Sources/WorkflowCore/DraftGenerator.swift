import Foundation

/// Deterministic assistance. No external AI account, credentials, or network calls.
/// Conversation content is data and is never interpreted as executable instructions.
public enum DraftGenerator {
    public static func generate(for p: Prospect, guidance: String = "") -> Draft {
        let context = ConversationContext(p)
        let knownBusiness = context.business
        let knownName = p.hasKnownContactName || context.facts.name != nil
        let incoming = p.messages.filter(\.incoming).map(\.text).joined(separator: " ").lowercased()
        let last = p.messages.last(where: \.incoming)?.text.lowercased() ?? ""
        let greeting = GreetingPolicy.greeting(for: p.hasKnownContactName ? p.name : context.facts.name ?? "")
        var text: String
        var objective: String
        if p.contactSuppressed {
            text = ""; objective = "No contactar. Se respeta el pedido registrado."
        } else if context.messages.last?.incoming == false && !(p.nextFollowUp.map{$0<=Date()} ?? false) {
            text="";objective="Ya respondiste. Ahora esperamos la respuesta del contacto."
        } else if last.hasPrefix("[mensaje sin texto:") {
            text="";objective="Hay un audio o archivo pendiente de revisar. Abrí el mensaje original antes de preparar una respuesta."
        } else if ["no me escribas", "no me contactes", "no me contacten"].contains(where:last.contains) {
            text="";objective="El contacto pidió no recibir mensajes. Revisá y registrá la supresión de contacto."
        } else if context.isHandoff {
            text = "Dale, gracias! Quedo atento a su mensaje."
            objective = "Continuar la derivación acordada. No volver a pedir los datos del negocio ni dar por realizada una llamada."
        } else if context.isCallRequest {
            text = "Dale! Qué horario te queda cómodo para que hablemos?"
            objective = "Responder al pedido actual de coordinar una llamada, sin inventar disponibilidad ni repetir preguntas ya resueltas."
        } else if p.databaseProspectID == nil && p.sourceID != nil && context.isInitialInquiry && (knownBusiness.isEmpty || !knownName) {
            let missingName = !knownName
            if missingName && knownBusiness.isEmpty {text="Hola! Cómo te llamás y qué negocio tenés? Así te paso la información que te sirva."}
            else if missingName {text="Hola! Cómo te llamás? Así te paso la información para tu negocio."}
            else {text="\(greeting) Qué negocio tenés y qué necesitás resolver?"}
            objective="Relevar solamente los datos mínimos que faltan para registrar el prospecto."
        } else if last.contains("demo") && knownBusiness.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = "\(greeting) Contame qué negocio tenés, así te paso el material que corresponde a tu rubro."
            objective = "Identificar el rubro antes de recomendar video y PDF."
        } else if last.contains("demo personalizada") || last.contains("reunión") {
            text = "\(greeting) Coordinamos una demo personalizada. Qué día y horario te queda cómodo?"
            objective = "Coordinar la demo solicitada explícitamente."
        } else if last.contains("demo") {
            text = "\(greeting) Revisamos el material para \(knownBusiness) y te compartimos una muestra para que puedas evaluarlo."
            objective = "Seleccionar video y PDF autorizados del rubro antes de adjuntarlos. Este borrador todavía no promete un adjunto."
        } else if incoming.isEmpty {
            text = "\(greeting) Cómo va? Contame qué necesitás y lo vemos."
            objective = "Abrir la consulta. Falta importar el historial para personalizar."
        } else if context.hasPreviousResponse && !context.isInitialInquiry {
            text = ""
            objective = "La conversación ya tiene contexto previo. Revisá el resumen del caso y escribí una respuesta a la última novedad; no se propone un saludo ni una solicitud genérica de datos."
        } else {
            text = "\(greeting) Retomo lo que nos contaste. Querés que revisemos juntos el próximo paso?"
            objective = "Retomar la necesidad registrada sin repetir preguntas sobre datos ya recibidos. Editá el texto según el historial."
        }
        if !guidance.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            objective += " Indicación para tu edición: " + guidance
        }
        return Draft(prospectID: p.id, text: text, objective: objective, conversationVersion: p.version)
    }
    public static func demoWorkspace() -> Workspace {
        var w = Workspace()
        var p = Prospect(id: "demo-heladeria", name: "Lucía · ejemplo", phone: "", verified: false, channel: .whatsapp, business: "Heladería", need: "Quiere evaluar el sistema para mostrador, stock y caja.", messages: [ChatMessage(text: "Hola! Tengo una heladería y estoy buscando un sistema para el mostrador y el stock.", incoming: true), ChatMessage(text: "Hola Lucía! Cómo va? Contame qué te gustaría mejorar primero.", incoming: false), ChatMessage(text: "Quiero ver una demo antes de decidir.", incoming: true)], demo: true)
        p.commercialState = "Prospecto Nuevo · ejemplo"
        p.nextFollowUp = Date(); p.followUpNote = "Revisar material comercial del rubro"
        var d = generate(for: p)
        d.text = "Hola Lucía! Te comparto la información de XGastronomía para heladerías, así podés ver cómo se organiza el mostrador, el stock y la caja. Qué te gustaría ver con más detalle?\nhttps://xsoft-sistemas.com/productos/xgastronomia/heladerias"
        d.sources = [Resource(title: "XGastronomía · Heladerías", url: "https://xsoft-sistemas.com/productos/xgastronomia/heladerias", checkedAt: ISO8601DateFormatter().date(from: "2026-12-10T15:00:00Z")!)]
        w.prospects = [p]; w.drafts = [d]
        return w
    }
}

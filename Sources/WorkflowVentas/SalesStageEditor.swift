import SwiftUI
import WorkflowCore

struct SalesStageBadge: View {
    let stage: SalesStage
    var compact = false
    private var color: Color {
        switch stage {
        case .noReply: return Color(red: 0.31, green: 0.35, blue: 0.42)
        case .consultation: return Color(red: 0.04, green: 0.35, blue: 0.50)
        case .interested: return Color(red: 0.11, green: 0.39, blue: 0.22)
        case .tooExpensive: return Color(red: 0.59, green: 0.23, blue: 0.02)
        case .pendingFeature: return Color(red: 0.46, green: 0.30, blue: 0.02)
        case .customer: return Color(red: 0.02, green: 0.35, blue: 0.36)
        case .waiting: return Color(red: 0.14, green: 0.28, blue: 0.60)
        case .doubtful: return Color(red: 0.39, green: 0.23, blue: 0.57)
        case .blocked: return Color(red: 0.65, green: 0.12, blue: 0.16)
        case .obsolete: return Color(red: 0.28, green: 0.29, blue: 0.31)
        }
    }
    var body: some View {
        Text(stage.title).font(.system(size: compact ? 13 : 15, weight: .semibold))
            .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 4 : 6)
            .foregroundStyle(color).background(color.opacity(0.12), in: Capsule())
    }
}
struct SalesStageEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let prospect: Prospect
    @State private var stage: SalesStage
    @State private var reason: String
    init(prospect: Prospect) {
        self.prospect = prospect
        _stage = State(initialValue: prospect.salesStage ?? .consultation)
        _reason = State(initialValue: prospect.salesStageReason ?? "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Clasificar contacto").font(.title2.bold())
            Picker("Estado", selection: $stage) { ForEach(SalesStage.allCases) { Text($0.title).tag($0) } }
            Text(stage.guidance).foregroundStyle(.secondary)
            TextField("Motivo y evidencia", text: $reason, axis: .vertical).lineLimit(3...6).textFieldStyle(.roundedBorder)
            if stage.suppressesContact { Text("Se cancelará el próximo seguimiento y se bloquearán las propuestas y aprobaciones de envío.").foregroundStyle(.red) }
            Text("Guardado local. El estado de XPortal se conserva hasta confirmar su registro en el sistema.").font(.system(size: 14)).foregroundStyle(.secondary)
            HStack {
                Button("Cancelar") { dismiss() }; Spacer()
                Button("Guardar estado") {
                    model.error = nil
                    model.run { try $0.classify(prospect.id, stage: stage, reason: reason) }
                    if model.error == nil { dismiss() }
                }.buttonStyle(.borderedProminent).disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.font(.system(size: 17)).padding(28).frame(width: 570)
    }
}

import SwiftUI

extension DeploymentTone {
    var color: Color {
        switch self {
        case .success: .green
        case .failure: .red
        case .progress: .orange
        case .neutral: .secondary
        }
    }
}

/// Área expandida de uma linha (D06): resumo, barra proporcional, etapas e botão Abrir.
struct LineDetailPanel: View {
    let detail: LineDetail
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(detail.headline)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.steps.isEmpty {
                StageBar(steps: detail.steps)
                ForEach(Array(detail.steps.enumerated()), id: \.offset) { _, step in
                    StageRow(step: step)
                }
            }
            HStack {
                Spacer()
                Button("Abrir", action: onOpen)
                    .buttonStyle(.link)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Barra com uma faixa por etapa, na cor do estado. Largura proporcional à duração.
private struct StageBar: View {
    let steps: [StageStep]

    var body: some View {
        let weights = StageStep.weights(for: steps)
        let total = max(weights.reduce(0, +), .leastNonzeroMagnitude)
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    Rectangle()
                        .fill(step.tone.color.opacity(step.state == .pending ? 0.25 : 1))
                        .frame(width: proxy.size.width * weights[index] / total)
                }
            }
        }
        .frame(height: 4)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

private struct StageRow: View {
    let step: StageStep

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: step.symbolName)
                .foregroundStyle(step.tone.color)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(step.title)
                .font(.caption)
                .foregroundStyle(step.state == .pending ? .secondary : .primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let durationText = step.durationText {
                Text(durationText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let state = switch step.state {
        case .done: "concluído"
        case .running: "em andamento"
        case .failed: "falhou"
        case .pending: "pendente"
        }
        return [step.title, state, step.durationText].compactMap { $0 }.joined(separator: ", ")
    }
}

#if DEBUG
#Preview("Detalhe da linha — com etapas") {
    LineDetailPanel(
        detail: LineDetail(headline: "Construindo há 1m 35s · média 2m 00s", steps: ComponentSamples.steps),
        onOpen: {}
    )
    .frame(width: 344).padding(8)
}

#Preview("Detalhe da linha — sem etapas") {
    LineDetailPanel(detail: LineDetail(headline: "Nenhum check neste commit.", steps: []), onOpen: {})
        .frame(width: 344).padding(8)
}
#endif

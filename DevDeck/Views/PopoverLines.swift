import SwiftUI

/// Linha de deploy da aba Vercel. Toque expande ou recolhe (D06).
struct DeploymentLineView: View {
    let row: DeploymentRow
    let model: PopoverViewModel

    var body: some View {
        ExpandableLine(
            key: .deployment(id: row.id),
            model: model,
            accessibilityLabel: "\(row.projectName), \(row.detail), \(row.timeLabel)",
            url: row.url
        ) {
            HStack(spacing: 10) {
                IconBadge(symbol: row.symbolName, tint: row.tone.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.projectName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(row.timeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Linha de PR da aba GitHub. Toque expande ou recolhe (D06).
struct PullRequestLineView: View {
    let row: PullRequestRow
    let model: PopoverViewModel

    var body: some View {
        ExpandableLine(
            key: .pullRequest(id: row.id),
            model: model,
            accessibilityLabel: "\(row.title), \(row.detail)",
            url: row.url
        ) {
            HStack(spacing: 10) {
                IconBadge(symbol: "arrow.triangle.pull", tint: .purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Linha de build da aba EAS (D09). Toque abre o build no navegador; não expande.
struct BuildLineView: View {
    let row: BuildRow
    let model: PopoverViewModel

    var body: some View {
        Button {
            model.open(row.url)
        } label: {
            HStack(spacing: 10) {
                IconBadge(symbol: row.symbolName, tint: row.tone.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.projectName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(row.timeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.projectName), \(row.detail), \(row.timeLabel)")
    }
}

#if DEBUG
private struct BuildLinePreview: View {
    let state: EASBuildState

    var body: some View {
        BuildLineView(
            row: BuildRow(
                id: "1",
                projectName: "Meu App",
                detail: "meu-app · production · iOS · " + EASPresentation.label(for: state),
                symbolName: EASPresentation.symbolName(for: state),
                tone: EASPresentation.tone(for: state),
                timeLabel: "há 2 min",
                url: URL(filePath: "/")
            ),
            model: PopoverViewModel(store: PreviewData.makeEmptyStore(), opener: SystemURLOpener(), now: .now)
        )
        .frame(width: 424)
    }
}

#Preview("Linha de build — falhou") { BuildLinePreview(state: .errored) }
#Preview("Linha de build — pronto") { BuildLinePreview(state: .finished) }
#Preview("Linha de build — compilando") { BuildLinePreview(state: .inProgress) }
#endif

/// Linha de execução de workflow da aba Workflows (D08). Toque abre a execução no navegador; não expande.
struct WorkflowLineView: View {
    let row: WorkflowRow
    let model: PopoverViewModel

    var body: some View {
        Button {
            model.open(row.url)
        } label: {
            HStack(spacing: 10) {
                IconBadge(symbol: row.symbolName, tint: .purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(row.timeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.title), \(row.detail), \(row.timeLabel)")
        .accessibilityHint("Abre a execução no navegador")
    }
}

/// Cabeçalho de uma linha que expande: a linha recolhida e, abaixo, a área expandida.
struct ExpandableLine<Content: View>: View {
    let key: LineKey
    let model: PopoverViewModel
    let accessibilityLabel: String
    let url: URL
    @ViewBuilder let content: Content

    var body: some View {
        let expanded = model.isExpanded(key)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Task { await model.toggleExpanded(key) }
            } label: {
                content
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(expanded ? "expandido" : "recolhido")

            if expanded, let detail = model.lineDetail(for: key) {
                LineDetailPanel(detail: detail, onOpen: { model.open(url) })
            }
        }
        .background {
            if expanded {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            }
        }
    }
}

/// Ícone quadrado da linha, com glifo e cor do estado.
struct IconBadge: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 24, height: 24)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("IconBadge — estados") {
    HStack(spacing: 12) {
        IconBadge(symbol: "checkmark", tint: DeploymentTone.success.color)
        IconBadge(symbol: "xmark", tint: DeploymentTone.failure.color)
        IconBadge(symbol: "circle.lefthalf.filled", tint: DeploymentTone.progress.color)
        IconBadge(symbol: "clock", tint: DeploymentTone.neutral.color)
    }
    .padding()
}

#Preview("Linha de deploy — construindo") {
    DeploymentLineView(
        row: ComponentSamples.deployment(
            "docs-portal", detail: "feat/previews · Construindo", symbol: "circle.lefthalf.filled",
            tone: .progress, time: "há 1 min"
        ),
        model: ComponentSamples.model
    )
    .frame(width: 344).padding(8)
}

#Preview("Linha de deploy — falhou") {
    DeploymentLineView(
        row: ComponentSamples.deployment(
            "checkout-api", detail: "fix/webhook-retry · Falhou no build", symbol: "xmark",
            tone: .failure, time: "há 7 min"
        ),
        model: ComponentSamples.model
    )
    .frame(width: 344).padding(8)
}

#Preview("Linha de deploy — pronto") {
    DeploymentLineView(
        row: ComponentSamples.deployment(
            "web-app", detail: "main · Pronto", symbol: "checkmark", tone: .success, time: "há 15 min"
        ),
        model: ComponentSamples.model
    )
    .frame(width: 344).padding(8)
}

#Preview("Linha de PR") {
    PullRequestLineView(row: ComponentSamples.pullRequest, model: ComponentSamples.model)
        .frame(width: 344).padding(8)
}

#Preview("Linha de workflow — rodando") {
    WorkflowLineView(row: ComponentSamples.workflow(symbol: "play.fill", time: "2 min"), model: ComponentSamples.model)
        .frame(width: 344).padding(8)
}

#Preview("Linha de workflow — na fila") {
    WorkflowLineView(row: ComponentSamples.workflow(symbol: "clock", time: "na fila"), model: ComponentSamples.model)
        .frame(width: 344).padding(8)
}
#endif

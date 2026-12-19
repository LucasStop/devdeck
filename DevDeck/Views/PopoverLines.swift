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
            LineBody(
                state: row.state, title: row.projectName, detail: row.detail,
                time: row.timeLabel, progress: row.progress
            )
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
            LineBody(
                state: row.state, title: row.title, detail: row.detail,
                time: row.timeLabel, progress: row.progress
            )
        }
    }
}

/// Conteúdo comum das linhas: ícone do estado, título em até 2 linhas, subtítulo, barra de andamento e tempo.
struct LineBody: View {
    let state: RowState
    let title: String
    let detail: String
    var time = ""
    var progress: Double?

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(state: state)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.primary.opacity(0.65))
                    .lineLimit(1)
                if let progress {
                    ProgressView(value: min(max(progress, 0), 1))
                        .tint(.orange)
                        .frame(width: 220)
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: 8)
            // "agora" repetiria o rodapé.
            if time != "agora", !time.isEmpty {
                Text(time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
            LineBody(state: row.state, title: row.projectName, detail: row.detail, time: row.timeLabel)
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
            LineBody(state: row.state, title: row.title, detail: row.detail, time: row.timeLabel)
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

/// Ícone quadrado da linha, com glifo, cor e fundo do estado.
struct IconBadge: View {
    let state: RowState

    var body: some View {
        Image(systemName: state.symbolName)
            .font(.caption.weight(.bold))
            .foregroundStyle(state.color)
            .frame(width: 24, height: 24)
            .background(state.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

extension RowState {
    var color: Color {
        switch self {
        case .failed: .red
        case .running: .orange
        case .ok: .green
        case .queued, .neutral: .secondary
        }
    }
}

#if DEBUG
#Preview("IconBadge — estados") {
    HStack(spacing: 12) {
        IconBadge(state: .failed)
        IconBadge(state: .running)
        IconBadge(state: .queued)
        IconBadge(state: .ok)
        IconBadge(state: .neutral)
    }
    .padding()
}

#Preview("Corpo da linha — título longo e andamento") {
    LineBody(
        state: .running,
        title: "feat(data): migrações e interface de armazenamento do catálogo",
        detail: "acme/loja #23 · CI rodando há 1m 42s", progress: 0.6
    )
    .frame(width: 424).padding(8)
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

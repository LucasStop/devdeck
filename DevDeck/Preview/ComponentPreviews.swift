#if DEBUG
import SwiftUI

/// Previews isolados de cada componente do popover (regra global: um `#Preview` por estado, para editar
/// uma peça sem carregar a tela). Os previews compostos da tela ficam em `PopoverPreviews.swift`.
@MainActor
private enum ComponentSamples {
    static let model = PopoverViewModel(
        store: PreviewData.makeEmptyStore(),
        opener: SystemURLOpener(),
        now: Date()
    )

    static func deployment(
        _ name: String, detail: String, symbol: String, tone: DeploymentTone, time: String
    ) -> DeploymentRow {
        DeploymentRow(
            id: "dpl_\(name)", projectName: name, branch: "main", detail: detail, symbolName: symbol,
            tone: tone, timeLabel: time, url: PreviewData.url("https://vercel.com/acme/\(name)")
        )
    }

    static let pullRequest = PullRequestRow(
        id: 1, title: "Adicionar previews SwiftUI das telas principais", repository: "lucasstop/devdeck",
        detail: "lucasstop/devdeck #54 · seu", timeLabel: "há 5 min",
        url: PreviewData.url("https://github.com/lucasstop/devdeck/pull/54")
    )

    static func workflow(symbol: String, time: String) -> WorkflowRow {
        WorkflowRow(
            id: 1, title: "CI", repository: "acme/devdeck", branch: "main", detail: "devdeck · main · push",
            symbolName: symbol, timeLabel: time, url: PreviewData.url("https://github.com/acme/devdeck/actions/runs/1")
        )
    }

    static let steps = [
        StageStep(title: "Na fila", state: .done, durationText: "10 s", duration: 10),
        StageStep(title: "Build", state: .done, durationText: "40 s", duration: 40),
        StageStep(title: "Deploy", state: .running, durationText: "20 s", duration: 20),
        StageStep(title: "Verificações", state: .pending, durationText: nil, duration: nil)
    ]
}

private struct TabPickerPreview: View {
    @State var tab: PopoverTab
    let workflowCount: Int?

    var body: some View {
        PopoverTabPicker(selection: $tab, deploymentCount: 3, pullRequestCount: 3, workflowCount: workflowCount)
            .frame(width: 344).padding(8)
    }
}

#Preview("Abas — Vercel") { TabPickerPreview(tab: .vercel, workflowCount: nil) }
#Preview("Abas — GitHub") { TabPickerPreview(tab: .github, workflowCount: nil) }
#Preview("Abas — Workflows com contador") { TabPickerPreview(tab: .workflows, workflowCount: 3) }
#Preview("Abas — Workflows antes da busca") { TabPickerPreview(tab: .workflows, workflowCount: nil) }

private struct SearchFieldPreview: View {
    @State var query: String
    let prompt: String

    var body: some View {
        PopoverSearchField(query: $query, prompt: prompt).frame(width: 344).padding(8)
    }
}

#Preview("Busca — vazia") { SearchFieldPreview(query: "", prompt: "Buscar workflow, repositório ou branch") }
#Preview("Busca — com texto") { SearchFieldPreview(query: "deploy", prompt: "Buscar projeto") }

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

#Preview("Ícone da menu bar — estados") {
    HStack(spacing: 16) {
        MenuBarStatusIcon(status: .ok)
        MenuBarStatusIcon(status: .failed)
        MenuBarStatusIcon(status: .noData)
    }
    .padding()
}
#endif

#if DEBUG
import SwiftUI

/// Dados de exemplo compartilhados pelos `#Preview` dos componentes, que ficam no arquivo de cada view.
@MainActor
enum ComponentSamples {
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
            tone: tone, timeLabel: time, url: PreviewData.url("https://vercel.com/acme/\(name)"),
            state: state(for: tone)
        )
    }

    static let pullRequest = PullRequestRow(
        id: 1, title: "Adicionar previews SwiftUI das telas principais", repository: "lucasstop/devdeck",
        detail: "lucasstop/devdeck #54 · você", timeLabel: "há 5 min",
        url: PreviewData.url("https://github.com/lucasstop/devdeck/pull/54")
    )

    static func workflow(symbol: String, time: String) -> WorkflowRow {
        WorkflowRow(
            id: 1, title: "CI", repository: "acme/devdeck", branch: "main", detail: "devdeck · main · push",
            symbolName: symbol, timeLabel: time, url: PreviewData.url("https://github.com/acme/devdeck/actions/runs/1"),
            state: symbol == "clock" ? .queued : .running
        )
    }

    private static func state(for tone: DeploymentTone) -> RowState {
        switch tone {
        case .success: .ok
        case .failure: .failed
        case .progress: .running
        case .neutral: .neutral
        }
    }

    static let steps = [
        StageStep(title: "Na fila", state: .done, durationText: "10 s", duration: 10),
        StageStep(title: "Build", state: .done, durationText: "40 s", duration: 40),
        StageStep(title: "Deploy", state: .running, durationText: "20 s", duration: 20),
        StageStep(title: "Verificações", state: .pending, durationText: nil, duration: nil)
    ]
}
#endif

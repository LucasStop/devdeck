#if DEBUG
import Foundation

extension PreviewGitHubClient {
    @MainActor
    static func sampleWorkflowRuns(now: Date) -> [String: [WorkflowRun]] {
        [
            "lucasstop/devdeck": [
                WorkflowRun(
                    id: 9_001, workflow: "CI", repository: "lucasstop/devdeck", branch: "62-workflows-tab",
                    event: "pull_request", status: .inProgress, startedAt: now.addingTimeInterval(-130),
                    url: PreviewData.url("https://github.com/lucasstop/devdeck/actions/runs/9001")
                ),
                WorkflowRun(
                    id: 9_002, workflow: "Lint", repository: "lucasstop/devdeck", branch: "main",
                    event: "push", status: .queued, startedAt: now.addingTimeInterval(-20),
                    url: PreviewData.url("https://github.com/lucasstop/devdeck/actions/runs/9002")
                )
            ],
            "acme/platform-api": [
                WorkflowRun(
                    id: 9_003, workflow: "Deploy", repository: "acme/platform-api", branch: "main",
                    event: "push", status: .inProgress, startedAt: now.addingTimeInterval(-300),
                    url: PreviewData.url("https://github.com/acme/platform-api/actions/runs/9003")
                )
            ]
        ]
    }
}
#endif

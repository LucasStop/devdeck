import Foundation

struct WorkflowRow: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let repository: String
    let branch: String
    let detail: String
    let symbolName: String
    let timeLabel: String
    let url: URL
    var state = RowState.running
}

/// Tempo da execução: rodando mostra há quanto tempo; na fila/esperando mostra "na fila".
enum WorkflowPresentation {
    static func timeLabel(for run: WorkflowRun, now: Date) -> String {
        guard run.status == .inProgress else { return "na fila" }
        let seconds = max(0, Int(now.timeIntervalSince(run.startedAt)))
        if seconds < 60 { return "\(seconds) s" }
        let minutes = seconds / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h"
    }

    static func symbolName(for status: WorkflowRunStatus) -> String {
        status == .inProgress ? "play.fill" : "clock"
    }
}

extension PopoverViewModel {
    /// Contador da aba: só existe depois da primeira busca (antes disso "0" seria mentira).
    var workflowCount: Int? {
        store.workflowAccounts.isEmpty ? nil : store.workflowRuns.count
    }

    func workflowSection(matching query: String) -> SourceSection<WorkflowRow> {
        if store.pullRequestsOutcome.isNotConfigured { return .notConfigured }
        if store.markedRepositoryCount == 0 { return .nothingMarked }
        if store.workflowAccounts.isEmpty { return .loading }
        if store.workflowAccounts.allSatisfy({ $0.outcome.isFailed }) {
            return .failed(message: failureMessages(
                store.workflowAccounts,
                service: .github,
                resource: "as execuções de workflow",
                tokenOwner: "do GitHub"
            ).map(\.text).joined(separator: "\n"))
        }
        return Self.section(
            alerts(workflowRows(store.workflowRuns), \.state).sorted { $0.state < $1.state },
            query: query,
            fields: { [$0.title, $0.repository, $0.branch] }
        )
    }

    /// Avisos por conta e por repositório que falharam, quando outros trouxeram dados.
    func workflowWarnings() -> [PopoverNotice] {
        guard !store.workflowAccounts.isEmpty, !store.workflowAccounts.allSatisfy({ $0.outcome.isFailed }) else {
            return []
        }
        return failureMessages(
            store.workflowAccounts,
            service: .github,
            resource: "as execuções de workflow",
            tokenOwner: "do GitHub"
        ) + partialMessages(store.workflowAccounts, service: .github)
    }

    private func workflowRows(_ runs: [WorkflowRun]) -> [WorkflowRow] {
        runs.map { run in
            let name = run.repository.split(separator: "/").last.map(String.init) ?? run.repository
            let account = store.sharedAccountLabel(for: run.accountId, service: .github)
            return WorkflowRow(
                id: run.id,
                title: run.workflow,
                repository: run.repository,
                branch: run.branch,
                detail: [name, run.branch, run.event, account].compactMap(\.self).joined(separator: " · "),
                symbolName: WorkflowPresentation.symbolName(for: run.status),
                timeLabel: WorkflowPresentation.timeLabel(for: run, now: now),
                url: run.url,
                state: run.status == .inProgress ? .running : .queued
            )
        }
    }
}

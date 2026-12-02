import Foundation

/// Estados de uma execução de workflow que contam como "em andamento" (US-07).
enum WorkflowRunStatus: String, Equatable, Hashable, Sendable {
    case queued
    case waiting
    case pending
    case inProgress = "in_progress"
}

/// Execução de GitHub Actions em andamento num repositório marcado.
struct WorkflowRun: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let workflow: String
    /// `owner/repo`.
    let repository: String
    let branch: String
    let event: String
    let status: WorkflowRunStatus
    let startedAt: Date
    let url: URL
    /// Conta que trouxe a execução. Define o rótulo no subtítulo quando há 2+ contas.
    var accountId: UUID?
}

/// Resultado de `fetchWorkflowRuns`: `notModified` (304) quando o ETag enviado ainda vale.
enum WorkflowRunsResult: Sendable {
    case notModified
    case runs([WorkflowRun], etag: String?)
}

import Foundation

enum CheckStatus: String, Equatable, Hashable, Sendable {
    case queued
    case inProgress = "in_progress"
    case completed
}

enum CheckConclusion: Equatable, Hashable, Sendable {
    case success
    case failure
    case neutral
    case skipped
    /// cancelled, timed_out, action_required e startup_failure: o check terminou sem passar.
    case failed
}

/// Check run do commit (`GET /repos/{o}/{r}/commits/{sha}/check-runs`).
struct CheckRun: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let status: CheckStatus
    let conclusion: CheckConclusion?
    let startedAt: Date?
    let completedAt: Date?

    var isFailure: Bool {
        status == .completed && (conclusion == .failure || conclusion == .failed)
    }
}

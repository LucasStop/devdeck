import Foundation

extension PopoverViewModel {
    func pullRequestRows(_ pullRequests: [PullRequest]) -> [PullRequestRow] {
        let ordered = pullRequests.sorted { ($0.ci ?? .neutral, $1.updatedAt) < ($1.ci ?? .neutral, $0.updatedAt) }
        return ordered.map { pullRequest in
            let role: String? = switch pullRequest.role {
            case .authored: "você"
            case .reviewRequested: "revisão pedida a você"
            case .organization: nil
            }
            let account = store.sharedAccountLabel(for: pullRequest.accountId, service: .github)
            var ci = pullRequest.ci.flatMap { $0.label.isEmpty ? nil : $0.label }
            let running = pullRequest.ci == .running
            if running, let startedAt = pullRequest.ciStartedAt {
                ci = "CI rodando há \(DurationText.format(now.timeIntervalSince(startedAt)))"
            }
            let parts = ["\(pullRequest.repository) #\(pullRequest.number)", ci, role, account].compactMap(\.self)
            return PullRequestRow(
                id: pullRequest.id,
                title: pullRequest.title,
                repository: pullRequest.repository,
                detail: parts.joined(separator: " · "),
                timeLabel: running ? "" : RelativeTime.label(since: pullRequest.updatedAt, now: now),
                url: pullRequest.url,
                state: pullRequest.ci ?? .neutral,
                progress: running ? pullRequest.ciProgress : nil
            )
        }
    }
}

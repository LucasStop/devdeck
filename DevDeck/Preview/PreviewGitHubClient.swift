#if DEBUG
import Foundation

struct PreviewGitHubClient: GitHubClientProtocol, Sendable {
    let pullRequests: [PullRequest]
    let organizationPullRequests: [String: [PullRequest]]
    let repositories: [GitHubRepository]
    let organizations: [GitHubOrganization]
    let checkRuns: [CheckRun]
    let login: String
    let error: (any Error)?
    var workflowRuns: [String: [WorkflowRun]] = [:]
    var workflowErrors: [String: any Error] = [:]

    func fetchWorkflowRuns(repository: String, token: String, etag: String?) async throws -> WorkflowRunsResult {
        if let error { throw error }
        if let failure = workflowErrors[repository] { throw failure }
        return .runs(workflowRuns[repository] ?? [], etag: nil)
    }

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if let error { throw error } else { return pullRequests }
    }

    func fetchRepositories(token: String) async throws -> [GitHubRepository] {
        if let error { throw error } else { return repositories }
    }

    func fetchOrganizations(token: String) async throws -> [GitHubOrganization] {
        if let error { throw error } else { return organizations }
    }

    func fetchOrganizationPullRequests(login: String, token: String) async throws -> [PullRequest] {
        if let error { throw error } else { return organizationPullRequests[login] ?? [] }
    }

    func fetchHeadSha(repository: String, number: Int, token: String) async throws -> String {
        if let error { throw error } else { return "previewsha1234567890" }
    }

    func fetchCheckRuns(repository: String, sha: String, token: String) async throws -> [CheckRun] {
        if let error { throw error } else { return checkRuns }
    }

    func fetchLogin(token: String) async throws -> String {
        if let error { throw error } else { return login }
    }

    @MainActor
    static func populated(
        now: Date = Date(),
        workflowErrors: [String: any Error] = [:]
    ) -> PreviewGitHubClient {
        PreviewGitHubClient(
            pullRequests: samplePullRequests(now: now),
            organizationPullRequests: [
                "acme-eng": [
                    PullRequest(
                        id: 1_003, number: 204, title: "Atualizar tokens de espaçamento no popover",
                        repository: "acme/design-system", author: "carlos-ui", role: .reviewRequested,
                        updatedAt: now.addingTimeInterval(-5_400),
                        url: PreviewData.url("https://github.com/acme/design-system/pull/204")
                    )
                ]
            ],
            repositories: [
                GitHubRepository(id: 1, fullName: "lucasstop/devdeck"),
                GitHubRepository(id: 2, fullName: "lucasstop/dotfiles"),
                GitHubRepository(id: 3, fullName: "acme/platform-api"),
                GitHubRepository(id: 4, fullName: "acme/design-system")
            ],
            organizations: [
                GitHubOrganization(id: 10, login: "devdeck-org"),
                GitHubOrganization(id: 11, login: "acme-eng")
            ],
            checkRuns: sampleCheckRuns(now: now),
            login: "lucasstop",
            error: nil,
            workflowRuns: sampleWorkflowRuns(now: now),
            workflowErrors: workflowErrors
        )
    }

    @MainActor
    private static func samplePullRequests(now: Date) -> [PullRequest] {
        [
            PullRequest(
                id: 1_001, number: 54, title: "Adicionar previews SwiftUI das telas principais",
                repository: "lucasstop/devdeck", author: "lucasstop", role: .authored,
                updatedAt: now.addingTimeInterval(-300),
                url: PreviewData.url("https://github.com/lucasstop/devdeck/pull/54")
            ),
            PullRequest(
                id: 1_002, number: 89, title: "Corrigir tratamento de rate limit na busca",
                repository: "acme/platform-api", author: "ana-dev", role: .reviewRequested,
                updatedAt: now.addingTimeInterval(-1_800),
                url: PreviewData.url("https://github.com/acme/platform-api/pull/89")
            )
        ]
    }

    private static func sampleCheckRuns(now: Date) -> [CheckRun] {
        [
            CheckRun(
                id: 1, name: "swiftlint", status: .completed, conclusion: .success,
                startedAt: now.addingTimeInterval(-120), completedAt: now.addingTimeInterval(-95)
            ),
            CheckRun(
                id: 2, name: "unit-tests", status: .inProgress, conclusion: nil,
                startedAt: now.addingTimeInterval(-45), completedAt: nil
            )
        ]
    }

    static func empty() -> PreviewGitHubClient {
        PreviewGitHubClient(
            pullRequests: [], organizationPullRequests: [:],
            repositories: [GitHubRepository(id: 1, fullName: "lucasstop/devdeck")],
            organizations: [], checkRuns: [], login: "lucasstop", error: nil
        )
    }

    static func failing(_ error: any Error) -> PreviewGitHubClient {
        PreviewGitHubClient(
            pullRequests: [], organizationPullRequests: [:], repositories: [],
            organizations: [], checkRuns: [], login: "lucasstop", error: error
        )
    }
}
#endif

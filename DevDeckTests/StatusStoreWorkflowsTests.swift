@testable import DevDeck
import Foundation
import Testing

/// Aba Workflows (US-07): busca por repositório marcado, falha isolada, janela de 120 s, ETag e backoff.
@MainActor
@Suite("StatusStore: workflows")
struct StatusStoreWorkflowsTests {
    private static let tokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]

    private static func makeStore(github: FakeGitHubClient, repositories: Set<String>) -> StatusStore {
        StatusStore(
            keychain: FakeKeychainStore(tokens),
            vercel: FakeVercelClient(),
            github: github,
            settings: makeSettings(repositories: repositories)
        )
    }

    private static func run(
        _ id: Int,
        _ repository: String,
        status: WorkflowRunStatus = .inProgress,
        startedAt: TimeInterval = 100
    ) throws -> WorkflowRun {
        WorkflowRun(
            id: id, workflow: "CI", repository: repository, branch: "main", event: "push", status: status,
            startedAt: Date(timeIntervalSince1970: startedAt),
            url: try #require(URL(string: "https://github.com/\(repository)/actions/runs/\(id)"))
        )
    }

    @Test("Soma as execuções dos repositórios marcados, mais recentes primeiro, e marca a conta")
    func aggregatesMarkedRepositories() async throws {
        let store = Self.makeStore(
            github: FakeGitHubClient(workflowRuns: [
                "acme/a": [try Self.run(1, "acme/a", startedAt: 100)],
                "acme/b": [try Self.run(2, "acme/b", startedAt: 200)],
                "acme/nao-marcado": [try Self.run(3, "acme/nao-marcado")]
            ]),
            repositories: ["acme/a", "acme/b"]
        )

        await store.refreshWorkflows()

        #expect(store.workflowRuns.map(\.id) == [2, 1])
        #expect(store.workflowRuns.allSatisfy { $0.accountId == TestAccounts.github.id })
        #expect(store.workflowsOutcome.isFailed == false)
    }

    @Test("Repositório com erro vira aviso e não apaga os outros")
    func repositoryFailureIsIsolated() async throws {
        let store = Self.makeStore(
            github: FakeGitHubClient(
                workflowRuns: ["acme/a": [try Self.run(1, "acme/a")]],
                workflowErrors: ["acme/b": APIError.forbidden]
            ),
            repositories: ["acme/a", "acme/b"]
        )

        await store.refreshWorkflows()

        #expect(store.workflowRuns.map(\.id) == [1])
        let partial = try #require(store.workflowAccounts.first?.partialErrors)
        #expect(partial.map(\.scope) == ["acme/b"])
        #expect(store.workflowsOutcome.isFailed == false)
    }

    @Test("Todos os repositórios com erro: a conta falha")
    func allRepositoriesFailing() async {
        let store = Self.makeStore(
            github: FakeGitHubClient(workflowErrors: ["acme/a": APIError.forbidden]),
            repositories: ["acme/a"]
        )

        await store.refreshWorkflows()

        #expect(store.workflowsOutcome.isFailed)
        #expect(store.workflowRuns.isEmpty)
    }

    @Test("Dentro de 120 s não busca de novo; force busca")
    func windowThrottlesAndForceBypasses() async {
        let calls = CallLog()
        let store = Self.makeStore(github: FakeGitHubClient(workflowCalls: calls), repositories: ["acme/a"])

        await store.refreshWorkflows()
        await store.refreshWorkflows()
        #expect(calls.count == 1)

        await store.refreshWorkflows(force: true)
        #expect(calls.count == 2)
    }

    @Test("ETag igual vira 304 e reaproveita a lista anterior")
    func notModifiedReusesList() async throws {
        let calls = CallLog()
        let store = Self.makeStore(
            github: FakeGitHubClient(
                workflowRuns: ["acme/a": [try Self.run(1, "acme/a")]],
                workflowETags: ["acme/a": "\"v1\""],
                workflowCalls: calls
            ),
            repositories: ["acme/a"]
        )

        await store.refreshWorkflows()
        await store.refreshWorkflows(force: true)

        #expect(calls.count == 2)
        #expect(store.workflowRuns.map(\.id) == [1])
        #expect(store.workflowCache.values.first?.etag == "\"v1\"")
    }

    @Test("Backoff do GitHub bloqueia a busca, inclusive com force")
    func backoffBlocksEvenForced() async {
        let calls = CallLog()
        let store = Self.makeStore(
            github: FakeGitHubClient(
                workflowErrors: ["acme/a": APIError.rateLimited(retryAfter: 90)],
                workflowCalls: calls
            ),
            repositories: ["acme/a"]
        )

        await store.refreshWorkflows()
        #expect(store.pullRequestsBackoff.isActive)
        await store.refreshWorkflows(force: true)

        #expect(calls.count == 1)
    }

    @Test("No máximo 4 repositórios em paralelo")
    func limitsParallelism() async {
        let probe = ConcurrencyProbe()
        let repositories = Set((1...10).map { "acme/r\($0)" })
        let store = Self.makeStore(
            github: FakeGitHubClient(workflowDelay: .milliseconds(30), workflowProbe: probe),
            repositories: repositories
        )

        await store.refreshWorkflows()

        #expect(probe.peak <= StatusStore.workflowParallelism)
        #expect(probe.peak > 1)
    }

    @Test("Organizações marcadas não geram chamada de workflow")
    func organizationsAreIgnored() async {
        let calls = CallLog()
        let store = StatusStore(
            keychain: FakeKeychainStore(Self.tokens),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(workflowCalls: calls),
            settings: makeSettings(organizations: ["acme-eng"])
        )

        await store.refreshWorkflows()

        #expect(calls.isEmpty)
    }
}

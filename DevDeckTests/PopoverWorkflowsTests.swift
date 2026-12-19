@testable import DevDeck
import Foundation
import Testing

/// Aba Workflows no popover (D08): contador, estados, linha e busca.
@MainActor
@Suite("PopoverViewModel: workflows")
struct PopoverWorkflowsTests {
    private static let now = Date(timeIntervalSince1970: 1_000)
    private static let tokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]

    private static func makeModel(
        github: FakeGitHubClient = FakeGitHubClient(),
        repositories: Set<String> = ["acme/devdeck"],
        fetch: Bool = true
    ) async -> PopoverViewModel {
        let store = StatusStore(
            keychain: FakeKeychainStore(tokens),
            vercel: FakeVercelClient(),
            github: github,
            settings: makeSettings(repositories: repositories)
        )
        await store.refresh()
        if fetch { await store.refreshWorkflows() }
        return PopoverViewModel(store: store, opener: FakeURLOpener(), now: now)
    }

    private static func run(
        _ id: Int,
        workflow: String = "CI",
        branch: String = "main",
        status: WorkflowRunStatus = .inProgress,
        startedAt: TimeInterval = 880
    ) throws -> WorkflowRun {
        WorkflowRun(
            id: id, workflow: workflow, repository: "acme/devdeck", branch: branch, event: "push", status: status,
            startedAt: Date(timeIntervalSince1970: startedAt),
            url: try #require(URL(string: "https://github.com/acme/devdeck/actions/runs/\(id)"))
        )
    }

    @Test("Antes da primeira busca: sem contador e seção carregando")
    func loadingBeforeFirstFetch() async {
        let model = await Self.makeModel(fetch: false)

        #expect(model.workflowCount == nil)
        #expect(model.workflowSection(matching: "") == .loading)
    }

    @Test("Linha mostra workflow, repositório, branch, evento e há quanto tempo roda; fila vira \"na fila\"")
    func rowsShowDetailAndTime() async throws {
        let model = await Self.makeModel(github: FakeGitHubClient(workflowRuns: [
            "acme/devdeck": [
                try Self.run(1, startedAt: 880),
                try Self.run(2, workflow: "Lint", status: .queued, startedAt: 500)
            ]
        ]))

        #expect(model.workflowCount == 2)
        guard case let .rows(rows) = model.workflowSection(matching: "") else {
            Issue.record("esperava linhas")
            return
        }
        #expect(rows[0].title == "CI")
        #expect(rows[0].detail == "devdeck · main · push")
        #expect(rows[0].timeLabel == "2 min")
        #expect(rows[0].symbolName == "play.fill")
        #expect(rows[1].timeLabel == "na fila")
        #expect(rows[1].symbolName == "clock")
    }

    @Test("Sem execução em andamento: vazio com contador 0")
    func emptyState() async {
        let model = await Self.makeModel()

        #expect(model.workflowCount == 0)
        #expect(model.workflowSection(matching: "") == .empty)
    }

    @Test("Sem repositório marcado: nada marcado")
    func nothingMarked() async {
        let model = await Self.makeModel(repositories: [])

        #expect(model.workflowSection(matching: "") == .nothingMarked)
    }

    @Test("Busca filtra por workflow, repositório ou branch")
    func searchFilters() async throws {
        let model = await Self.makeModel(github: FakeGitHubClient(workflowRuns: [
            "acme/devdeck": [
                try Self.run(1, workflow: "CI", branch: "feat/abc"),
                try Self.run(2, workflow: "Deploy", branch: "main")
            ]
        ]))

        func ids(_ query: String) -> [Int] {
            guard case let .rows(rows) = model.workflowSection(matching: query) else { return [] }
            return rows.map(\.id)
        }
        #expect(ids("deploy") == [2])
        #expect(ids("FEAT") == [1])
        #expect(ids("acme/dev").count == 2)
        #expect(model.workflowSection(matching: "zzz") == .noMatch)
    }

    @Test("Repositório com erro vira aviso acima das linhas")
    func partialWarning() async throws {
        let model = await Self.makeModel(
            github: FakeGitHubClient(
                workflowRuns: ["acme/ok": [try Self.run(1)]],
                workflowErrors: ["acme/bloqueado": APIError.rateLimited(retryAfter: 60)]
            ),
            repositories: ["acme/ok", "acme/bloqueado"]
        )

        let warnings = model.accountWarnings(for: .workflows).map(\.text)

        #expect(warnings.count == 1)
        #expect(warnings[0].hasPrefix("acme/bloqueado: não deu para buscar (429)."))
        #expect(warnings[0].contains("tenta de novo sozinho"))
    }

    @Test("Tempo rodando: segundos, minutos e horas")
    func timeLabels() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        func label(_ seconds: TimeInterval) throws -> String {
            WorkflowPresentation.timeLabel(for: try Self.run(1, startedAt: 10_000 - seconds), now: now)
        }
        #expect(try label(5) == "5 s")
        #expect(try label(150) == "2 min")
        #expect(try label(7_300) == "2 h")
    }
}

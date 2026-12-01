@testable import DevDeck
import Foundation
import Testing

@MainActor
@Suite("PopoverViewModel")
struct PopoverViewModelTests {
    private static let bothTokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]
    private static let now = Date(timeIntervalSince1970: 1_000)

    private static func makeStore(
        tokens: [KeychainAccount: String],
        vercel: FakeVercelClient = FakeVercelClient(),
        github: FakeGitHubClient = FakeGitHubClient()
    ) -> StatusStore {
        StatusStore(keychain: FakeKeychainStore(tokens), vercel: vercel, github: github, settings: makeSettings())
    }

    private static func deploymentIDs(_ section: SourceSection<DeploymentRow>) -> [String] {
        guard case let .rows(rows) = section else { return [] }
        return rows.map(\.id)
    }

    @Test("Mostra só o deploy mais recente de cada projeto, do mais novo para o mais antigo")
    func latestDeployPerProjectNewestFirst() async throws {
        let siteDeploys = [
            try makeDeployment(id: "d1", state: .ready, createdAt: 100),
            try makeDeployment(id: "d2", state: .error, createdAt: 200)
        ]
        let apiProject = VercelProject(id: "prj_api", name: "api-pucpr")
        let apiDeploys = [
            try makeDeployment(
                id: "d3",
                state: .ready,
                createdAt: 150,
                projectId: apiProject.id,
                projectName: apiProject.name
            )
        ]
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(
                projects: [project, apiProject],
                deploymentsByProject: [project.id: siteDeploys, apiProject.id: apiDeploys]
            )
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(Self.deploymentIDs(model.deploymentSection) == ["d2", "d3"])
    }

    @Test("Linha do deploy mostra branch, estado em texto e horário relativo")
    func deploymentRowShowsBranchStateAndTime() async throws {
        let deploys = [try makeDeployment(id: "d1", state: .error, createdAt: 880, branch: "feat/checkout")]
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deploys])
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        guard case let .rows(rows) = model.deploymentSection, let row = rows.first else {
            Issue.record("Esperava uma linha de deploy")
            return
        }
        #expect(row.projectName == "site-pucpr")
        #expect(row.detail == "feat/checkout · Falhou no build")
        #expect(row.tone == .failure)
        #expect(row.symbolName == "xmark")
        #expect(row.timeLabel == "há 2 min")
    }

    @Test("Estado do deploy tem texto e glifo, não só cor")
    func deploymentStatesHaveTextAndSymbol() {
        #expect(DeploymentPresentation.label(for: .ready) == "Pronto")
        #expect(DeploymentPresentation.label(for: .building) == "Construindo")
        #expect(DeploymentPresentation.label(for: .canceled) == "Cancelado")
        #expect(DeploymentPresentation.symbolName(for: .error) == "xmark")
        #expect(DeploymentPresentation.tone(for: .ready) == .success)
        #expect(DeploymentPresentation.tone(for: .queued) == .progress)
        #expect(DeploymentPresentation.tone(for: .unknown) == .neutral)
    }

    @Test("Tempo relativo em pt-BR nas faixas da lista")
    func relativeTimeLabels() {
        let base = Date(timeIntervalSince1970: 0)
        func label(_ seconds: TimeInterval) -> String {
            RelativeTime.label(since: base, now: base.addingTimeInterval(seconds))
        }

        #expect(label(0) == "agora")
        #expect(label(59) == "agora")
        #expect(label(60) == "há 1 min")
        #expect(label(3_599) == "há 59 min")
        #expect(label(3_600) == "há 1 h")
        #expect(label(86_400) == "ontem")
        #expect(label(2 * 86_400) == "há 2 d")
    }

    @Test("Fila de PRs mostra papel e repositório, e clique abre a URL")
    func pullRequestRowsAndOpen() async throws {
        let prs = [
            try makePullRequest(id: 1, number: 14, repository: "acme/ong-painel", role: .reviewRequested),
            try makePullRequest(id: 2, number: 21, repository: "acme/rastreador", role: .authored)
        ]
        let store = Self.makeStore(tokens: Self.bothTokens, github: FakeGitHubClient(pullRequests: prs))
        await store.refresh()
        let opener = FakeURLOpener()
        let model = PopoverViewModel(store: store, opener: opener, now: Self.now)

        guard case let .rows(rows) = model.pullRequestSection, let first = rows.first else {
            Issue.record("Esperava linhas de PR")
            return
        }
        #expect(rows.map(\.detail) == ["acme/ong-painel #14 · revisão pedida", "acme/rastreador #21 · seu"])

        model.open(first.url)

        #expect(opener.openedURLs == [first.url])
        #expect(first.url.absoluteString == "https://github.com/acme/ong-painel/pull/14")
    }

    @Test("Resumo da fila conta PRs seus e de revisão, com plural certo")
    func pullRequestSummaryPluralizes() async throws {
        let prs = [
            try makePullRequest(id: 1, number: 1, repository: "acme/a", role: .authored),
            try makePullRequest(id: 2, number: 2, repository: "acme/a", role: .authored),
            try makePullRequest(id: 3, number: 3, repository: "acme/a", role: .reviewRequested)
        ]
        let store = Self.makeStore(tokens: Self.bothTokens, github: FakeGitHubClient(pullRequests: prs))
        await store.refresh()
        #expect(PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now).pullRequestSummary
            == "2 seus · 1 revisão")

        let oneAuthored = [
            try makePullRequest(id: 4, number: 4, repository: "acme/a", role: .authored),
            try makePullRequest(id: 5, number: 5, repository: "acme/a", role: .reviewRequested),
            try makePullRequest(id: 6, number: 6, repository: "acme/a", role: .reviewRequested)
        ]
        let otherStore = Self.makeStore(tokens: Self.bothTokens, github: FakeGitHubClient(pullRequests: oneAuthored))
        await otherStore.refresh()
        #expect(PopoverViewModel(store: otherStore, opener: FakeURLOpener(), now: Self.now).pullRequestSummary
            == "1 seu · 2 revisões")
    }

    @Test("Erro do GitHub mostra a causa e não esconde os deploys da Vercel")
    func githubErrorKeepsDeploymentsVisible() async throws {
        let deploys = [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deploys]),
            github: FakeGitHubClient(error: APIError.unauthorized)
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(Self.deploymentIDs(model.deploymentSection) == ["d1"])
        #expect(model.pullRequestSection == .failed(
            message: "Não deu para buscar os PRs (401). O token do GitHub expirou ou foi revogado."
        ))
        #expect(model.pullRequestSummary == nil)
    }

    @Test("Erro de servidor da Vercel mostra o código e pede nova tentativa")
    func vercelServerErrorMessage() async throws {
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(error: APIError.serverError(statusCode: 503)),
            github: FakeGitHubClient()
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.deploymentSection == .failed(
            message: "Não deu para buscar os deploys (503). Tente de novo em instantes."
        ))
    }

    @Test("Sem tokens vira o estado de primeiro uso (D03)")
    func withoutTokensIsUnconfigured() async {
        let store = Self.makeStore(tokens: [:])
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.isUnconfigured)
        #expect(model.deploymentSection == .notConfigured)
        #expect(model.pullRequestSection == .notConfigured)
    }

    @Test("Token só da Vercel deixa a fila do GitHub como não configurada")
    func partialTokensAreReportedPerSection() async {
        let store = Self.makeStore(tokens: [.vercel: "vercel-test"])
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.isUnconfigured == false)
        #expect(model.deploymentSection == .empty)
        #expect(model.pullRequestSection == .notConfigured)
    }

    @Test("Listas vazias com tokens válidos mostram estado vazio e rodapé de atualização")
    func emptyListsWithValidTokens() async {
        let store = Self.makeStore(tokens: Self.bothTokens)
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Date())

        #expect(model.deploymentSection == .empty)
        #expect(model.pullRequestSection == .empty)
        #expect(model.footerText == "Atualizado agora")
    }
}

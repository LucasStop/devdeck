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
        github: FakeGitHubClient = FakeGitHubClient(),
        settings: SettingsStore = makeSettings(
            monitored: ["prj_site", "prj_api"],
            repositories: ["acme/ong-painel", "acme/rastreador", "acme/a"]
        )
    ) -> StatusStore {
        StatusStore(keychain: FakeKeychainStore(tokens), vercel: vercel, github: github, settings: settings)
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

        #expect(Self.deploymentIDs(model.deploymentSection(matching: "")) == ["d2", "d3"])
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

        guard case let .rows(rows) = model.deploymentSection(matching: ""), let row = rows.first else {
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

        guard case let .rows(rows) = model.pullRequestSection(matching: ""), let first = rows.first else {
            Issue.record("Esperava linhas de PR")
            return
        }
        #expect(rows.map(\.detail) == ["acme/ong-painel #14 · revisão pedida a você", "acme/rastreador #21 · você"])

        model.open(first.url)

        #expect(opener.openedURLs == [first.url])
        #expect(first.url.absoluteString == "https://github.com/acme/ong-painel/pull/14")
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

        #expect(Self.deploymentIDs(model.deploymentSection(matching: "")) == ["d1"])
        #expect(model.pullRequestSection(matching: "") == .failed(
            message: "O GitHub recusou o token da conta Pessoal."
        ))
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

        #expect(model.deploymentSection(matching: "") == .failed(
            message: "Não deu para buscar os deploys (503). Tente de novo em instantes."
        ))
    }

    @Test("Sem tokens vira o estado de primeiro uso (D03)")
    func withoutTokensIsUnconfigured() async {
        let store = Self.makeStore(tokens: [:])
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.isUnconfigured)
        #expect(model.deploymentSection(matching: "") == .notConfigured)
        #expect(model.pullRequestSection(matching: "") == .notConfigured)
    }

    @Test("Token só da Vercel deixa a fila do GitHub como não configurada")
    func partialTokensAreReportedPerSection() async {
        let store = Self.makeStore(tokens: [.vercel: "vercel-test"])
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.isUnconfigured == false)
        #expect(model.deploymentSection(matching: "") == .empty)
        #expect(model.pullRequestSection(matching: "") == .notConfigured)
    }

    @Test("Listas vazias com tokens válidos mostram estado vazio e rodapé de atualização")
    func emptyListsWithValidTokens() async {
        let store = Self.makeStore(tokens: Self.bothTokens)
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Date())

        #expect(model.deploymentSection(matching: "") == .empty)
        #expect(model.pullRequestSection(matching: "") == .empty)
        #expect(model.footerText == "Atualizado agora")
    }

    private static func pullRequestIDs(_ section: SourceSection<PullRequestRow>) -> [Int] {
        guard case let .rows(rows) = section else { return [] }
        return rows.map(\.id)
    }

    @Test("Aba sem nada marcado mostra aviso e contagem zero")
    func nothingMarkedShowsNoticeAndZeroCount() async {
        let store = Self.makeStore(tokens: Self.bothTokens, settings: makeSettings())
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.deploymentSection(matching: "") == .nothingMarked)
        #expect(model.pullRequestSection(matching: "") == .nothingMarked)
        #expect(model.deploymentCount == 0)
        #expect(model.pullRequestCount == 0)
    }

    @Test("Busca de deploys casa nome do projeto ou branch, sem diferenciar maiúscula")
    func deploymentSearchMatchesNameOrBranch() async throws {
        let apiProject = VercelProject(id: "prj_api", name: "api-pucpr")
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(
                projects: [project, apiProject],
                deploymentsByProject: [
                    project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100, branch: "feat/Checkout")],
                    apiProject.id: [try makeDeployment(
                        id: "d2",
                        state: .ready,
                        createdAt: 100,
                        projectId: apiProject.id,
                        projectName: apiProject.name
                    )]
                ]
            )
        )
        await store.refresh()
        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(Self.deploymentIDs(model.deploymentSection(matching: "CHECKOUT")) == ["d1"])
        #expect(Self.deploymentIDs(model.deploymentSection(matching: "api-")) == ["d2"])
        #expect(model.deploymentSection(matching: "xyz") == .noMatch)
        #expect(Self.deploymentIDs(model.deploymentSection(matching: "  ")).count == 2)
        #expect(model.deploymentCount == 2)
    }

    @Test("Busca de PRs casa título ou repositório")
    func pullRequestSearchMatchesTitleOrRepository() async throws {
        let prs = [
            try makePullRequest(id: 1, number: 14, repository: "acme/ong-painel", role: .reviewRequested),
            try makePullRequest(id: 2, number: 21, repository: "acme/rastreador", role: .authored)
        ]
        let store = Self.makeStore(tokens: Self.bothTokens, github: FakeGitHubClient(pullRequests: prs))
        await store.refresh()
        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(Self.pullRequestIDs(model.pullRequestSection(matching: "ong-PAINEL")) == [1])
        #expect(Self.pullRequestIDs(model.pullRequestSection(matching: "exemplo 21")) == [2])
        #expect(model.pullRequestSection(matching: "nada") == .noMatch)
        #expect(model.pullRequestCount == 2)
    }

    @Test("PR de organização mostra repositório e número, sem papel do usuário")
    func organizationRowHasNoRoleLabel() async throws {
        let orgPullRequest = try makePullRequest(id: 2, number: 7, repository: "pucpr-labs/infra", role: .organization)
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(organizationPullRequests: ["pucpr-labs": [orgPullRequest]]),
            settings: makeSettings(organizations: ["pucpr-labs"])
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        guard case let .rows(rows) = model.pullRequestSection(matching: "") else {
            Issue.record("A aba deveria listar o PR da organização")
            return
        }
        #expect(rows.map(\.detail) == ["pucpr-labs/infra #7"])
    }

    @Test("Só organização marcada tira o aviso de nada marcado da aba GitHub")
    func organizationMarkedClearsNothingMarkedNotice() async {
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(),
            settings: makeSettings(organizations: ["pucpr-labs"])
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        #expect(model.pullRequestSection(matching: "") == .empty)
    }
}

// Extensão no mesmo arquivo: usa os helpers privados sem estourar o corpo da suíte.
extension PopoverViewModelTests {
    @Test("Só alertas: falha antes de andamento, pronto some, contador só do que pede atenção")
    func onlyAlerts() async throws {
        let deploys = [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]
        let store = Self.makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deploys]),
            github: FakeGitHubClient()
        )
        await store.refresh()

        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now, onlyAlerts: true)

        #expect(model.deploymentSection(matching: "") == .empty)
        #expect(model.badge(for: .vercel) == nil)
    }
}

@testable import DevDeck
import Foundation
import Testing

/// Agregação de várias contas no StatusStore (D07): busca por conta, dedup por id e URL, erro isolado por conta.
@MainActor
@Suite("StatusStore: várias contas")
struct StatusStoreAccountsTests {
    private static let workVercelKey = KeychainAccount.token(for: TestAccounts.workVercel)
    private static let workGitHubKey = KeychainAccount.token(for: TestAccounts.workGitHub)
    private static let api = VercelProject(id: "prj_api", name: "api-pucpr")

    private static let tokens: [KeychainAccount: String] = [
        .vercel: "vercel-test",
        .github: "github-test",
        workVercelKey: "work-vercel",
        workGitHubKey: "work-github"
    ]

    private static func makeStore(
        tokens: [KeychainAccount: String] = Self.tokens,
        vercel: FakeVercelClient = FakeVercelClient(),
        github: FakeGitHubClient = FakeGitHubClient(),
        settings: SettingsStore
    ) -> StatusStore {
        StatusStore(keychain: FakeKeychainStore(tokens), vercel: vercel, github: github, settings: settings)
    }

    /// Duas contas da Vercel: a pessoal marca `personal`, a de trabalho marca `work`.
    private static func twoVercelAccounts(personal: Set<String>, work: Set<String>) -> SettingsStore {
        let settings = makeSettings(monitored: personal, accounts: [TestAccounts.vercel, TestAccounts.workVercel])
        settings.setSelection(AccountSelection(projectIds: work), for: TestAccounts.workVercel.id)
        return settings
    }

    @Test("Busca deploys das contas em paralelo e marca cada deploy com a conta de origem")
    func deploymentsFromEachAccountAreTagged() async throws {
        let store = Self.makeStore(
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
                deploymentsByProject: [
                    project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                    Self.api.id: [try makeDeployment(
                        id: "d2", state: .ready, createdAt: 200, projectId: Self.api.id, projectName: Self.api.name
                    )]
                ]
            ),
            settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id])
        )

        await store.refresh()

        #expect(Set(store.deployments.map(\.id)) == ["d1", "d2"])
        #expect(store.deployments.first { $0.id == "d1" }?.accountId == TestAccounts.vercel.id)
        #expect(store.deployments.first { $0.id == "d2" }?.accountId == TestAccounts.workVercel.id)
        #expect(store.status == .ok)
    }

    @Test("Mesmo deploy visto por duas contas aparece uma vez")
    func sameDeploymentCountsOnce() async throws {
        let store = Self.makeStore(
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project], "work-vercel": [project]],
                deploymentsByProject: [project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]]
            ),
            settings: Self.twoVercelAccounts(personal: [project.id], work: [project.id])
        )

        await store.refresh()

        #expect(store.deployments.map(\.id) == ["d1"])
    }

    @Test("PR com a mesma URL em duas contas aparece uma vez")
    func samePullRequestCountsOnce() async throws {
        let pullRequest = try makePullRequest(id: 1, number: 7, repository: "acme/devdeck", role: .authored)
        let settings = makeSettings(
            repositories: ["acme/devdeck"],
            accounts: [TestAccounts.github, TestAccounts.workGitHub]
        )
        settings.setSelection(AccountSelection(repositories: ["acme/devdeck"]), for: TestAccounts.workGitHub.id)
        let store = Self.makeStore(
            github: FakeGitHubClient(pullRequestsByToken: [
                "github-test": [pullRequest],
                "work-github": [pullRequest]
            ]),
            settings: settings
        )

        await store.refresh()

        #expect(store.pullRequests.count == 1)
        #expect(store.pullRequestAccounts.count == 2)
    }

    @Test("Erro de uma conta não apaga os deploys das outras e aparece só nela")
    func partialErrorKeepsOtherAccounts() async throws {
        let store = Self.makeStore(
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
                failingTokens: ["work-vercel"],
                deploymentsByProject: [project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]]
            ),
            settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id])
        )

        await store.refresh()

        #expect(store.deployments.map(\.id) == ["d1"])
        #expect(store.deploymentAccounts.count == 2)
        let failed = store.deploymentAccounts.filter { $0.outcome.isFailed }.map(\.account.id)
        #expect(failed == [TestAccounts.workVercel.id])
        #expect(store.deploymentsOutcome.isFailed)
        #expect(store.status == .noData)
    }

    @Test("Ícone considera todas as contas: deploy com erro em uma conta deixa o ícone vermelho")
    func iconSeesFailureInAnyAccount() async throws {
        let store = Self.makeStore(
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
                deploymentsByProject: [
                    project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                    Self.api.id: [try makeDeployment(
                        id: "d2", state: .error, createdAt: 200, projectId: Self.api.id, projectName: Self.api.name
                    )]
                ]
            ),
            settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id])
        )

        await store.refresh()

        #expect(store.status == .failed)
    }

    @Test("Conta sem token fica de fora da busca, sem erro")
    func accountWithoutTokenIsSkipped() async throws {
        let store = Self.makeStore(
            tokens: [.vercel: "vercel-test"],
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
                deploymentsByProject: [project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]]
            ),
            settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id])
        )

        await store.refresh()

        #expect(store.deploymentAccounts.map(\.account.id) == [TestAccounts.vercel.id])
        #expect(store.deployments.map(\.id) == ["d1"])
        #expect(store.deploymentsOutcome.isFailed == false)
    }

    @Test("Nenhuma conta com token: serviço fica como não configurado")
    func noTokensMeansNotConfigured() async {
        let store = Self.makeStore(
            tokens: [:],
            settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id])
        )

        await store.refresh()

        #expect(store.deploymentsOutcome.isNotConfigured)
        #expect(store.deployments.isEmpty)
    }

    @Test("Rótulo da conta só aparece com 2+ contas no serviço")
    func accountLabelOnlyWithTwoAccounts() {
        let two = Self.makeStore(settings: Self.twoVercelAccounts(personal: [], work: []))
        #expect(two.sharedAccountLabel(for: TestAccounts.workVercel.id, service: .vercel) == "Trabalho")

        let one = Self.makeStore(settings: makeSettings(accounts: [TestAccounts.vercel]))
        #expect(one.sharedAccountLabel(for: TestAccounts.vercel.id, service: .vercel) == nil)
    }

    @Test("Contagem de marcados soma as contas")
    func markedCountsSumAccounts() {
        let store = Self.makeStore(settings: Self.twoVercelAccounts(personal: [project.id], work: [Self.api.id]))

        #expect(store.markedProjectCount == 2)
    }
}

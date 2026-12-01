@testable import DevDeck
import Foundation
import Testing

@MainActor
private func makeStore(
    tokens: [KeychainAccount: String],
    vercel: FakeVercelClient = FakeVercelClient(),
    github: FakeGitHubClient = FakeGitHubClient(),
    settings: SettingsStore = makeSettings(monitored: [project.id], repositories: ["acme/devdeck"])
) -> StatusStore {
    StatusStore(keychain: FakeKeychainStore(tokens), vercel: vercel, github: github, settings: settings)
}

@Suite("StatusStore")
struct StatusStoreTests {
    private static let bothTokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]

    @Test("Só consulta deploys dos projetos monitorados")
    @MainActor
    func filtersToMonitoredProjects() async throws {
        let api = VercelProject(id: "prj_api", name: "api-pucpr")
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(
                projects: [project, api],
                deploymentsByProject: [
                    project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                    api.id: [try makeDeployment(
                        id: "d2",
                        state: .error,
                        createdAt: 100,
                        projectId: api.id,
                        projectName: api.name
                    )]
                ]
            ),
            settings: makeSettings(monitored: [api.id])
        )

        await store.refresh()

        #expect(store.deployments.map(\.id) == ["d2"])
        #expect(store.status == .failed)
    }

    @Test("Verde quando o deploy mais recente de cada projeto está pronto")
    @MainActor
    func greenWhenAllDeploysAreHealthy() async throws {
        let deployments = [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments])
        )

        await store.refresh()

        #expect(store.status == .ok)
        #expect(store.deployments.map(\.id) == ["d1"])
    }

    @Test("Vermelho quando o deploy mais recente de um projeto falhou")
    @MainActor
    func redWhenLatestDeployFailed() async throws {
        let deployments = [
            try makeDeployment(id: "d1", state: .ready, createdAt: 100),
            try makeDeployment(id: "d2", state: .error, createdAt: 200)
        ]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments])
        )

        await store.refresh()

        #expect(store.status == .failed)
    }

    @Test("Erro antigo não mantém o vermelho quando o deploy mais recente está pronto")
    @MainActor
    func oldFailureDoesNotStayRed() async throws {
        let deployments = [
            try makeDeployment(id: "d1", state: .error, createdAt: 100),
            try makeDeployment(id: "d2", state: .ready, createdAt: 200)
        ]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments])
        )

        await store.refresh()

        #expect(store.status == .ok)
    }

    @Test("Vermelho continua quando há falha de deploy e erro no GitHub")
    @MainActor
    func redWinsOverGitHubError() async throws {
        let deployments = [try makeDeployment(id: "d1", state: .error, createdAt: 100)]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments]),
            github: FakeGitHubClient(error: FakeFailure())
        )

        await store.refresh()

        #expect(store.status == .failed)
    }

    @Test("Cinza sem nenhum token configurado")
    @MainActor
    func grayWithoutTokens() async {
        let store = makeStore(tokens: [:])

        await store.refresh()

        #expect(store.status == .noData)
    }

    @Test("Cinza quando a consulta da Vercel falha")
    @MainActor
    func grayWhenVercelQueryFails() async {
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(error: FakeFailure())
        )

        await store.refresh()

        #expect(store.status == .noData)
    }

    @Test("Cinza quando o GitHub falha e não há deploy com erro")
    @MainActor
    func grayWhenGitHubFailsWithoutDeployFailure() async throws {
        let deployments = [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments]),
            github: FakeGitHubClient(error: FakeFailure())
        )

        await store.refresh()

        #expect(store.status == .noData)
    }

    @Test("Cinza quando a Vercel responde sem projetos ou deploys")
    @MainActor
    func grayWithoutDeploymentData() async {
        let store = makeStore(tokens: [.vercel: "vercel-test"])

        await store.refresh()

        #expect(store.status == .noData)
    }

    @Test("Nada marcado não busca deploys e a fonte não fica com erro")
    @MainActor
    func nothingMarkedSkipsVercel() async throws {
        let deployments = [try makeDeployment(id: "d1", state: .error, createdAt: 100)]
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments]),
            settings: makeSettings()
        )

        await store.refresh()

        #expect(store.deployments.isEmpty)
        #expect(store.deploymentsOutcome.isFailed == false)
        #expect(store.status != .failed)
    }

    @Test("Ícone ignora projeto desmarcado: falha fora da seleção não deixa vermelho")
    @MainActor
    func unmarkedProjectFailureIsIgnored() async throws {
        let api = VercelProject(id: "prj_api", name: "api-pucpr")
        let store = makeStore(
            tokens: Self.bothTokens,
            vercel: FakeVercelClient(
                projects: [project, api],
                deploymentsByProject: [
                    project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                    api.id: [try makeDeployment(
                        id: "d2",
                        state: .error,
                        createdAt: 100,
                        projectId: api.id,
                        projectName: api.name
                    )]
                ]
            ),
            settings: makeSettings(monitored: [project.id])
        )

        await store.refresh()

        #expect(store.status == .ok)
        #expect(store.deployments.map(\.id) == ["d1"])
    }

    @Test("PRs ficam só dos repositórios marcados")
    @MainActor
    func pullRequestsFilteredByMarkedRepositories() async throws {
        let store = makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(pullRequests: [
                try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored),
                try makePullRequest(id: 2, number: 2, repository: "acme/outro", role: .reviewRequested)
            ]),
            settings: makeSettings(repositories: ["acme/devdeck"])
        )

        await store.refresh()

        #expect(store.pullRequests.map(\.id) == [1])
    }

    @Test("Nenhum repositório marcado deixa a fila vazia e não vira erro")
    @MainActor
    func noMarkedRepositoriesLeavesQueueEmpty() async throws {
        let store = makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(pullRequests: [
                try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored)
            ]),
            settings: makeSettings(monitored: [project.id])
        )

        await store.refresh()

        #expect(store.pullRequests.isEmpty)
        #expect(store.pullRequestsOutcome.isFailed == false)
    }

    @Test("PRs de organização marcada entram junto com os repos marcados, sem duplicar")
    @MainActor
    func organizationPullRequestsUnionWithoutDuplicates() async throws {
        let shared = try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored, updatedAt: 300)
        let orgOnly = try makePullRequest(
            id: 2,
            number: 7,
            repository: "pucpr-labs/infra",
            role: .organization,
            updatedAt: 200
        )
        let store = makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(
                pullRequests: [shared],
                organizationPullRequests: ["pucpr-labs": [shared, orgOnly]]
            ),
            settings: makeSettings(repositories: ["acme/devdeck"], organizations: ["pucpr-labs"])
        )

        await store.refresh()

        #expect(store.pullRequests.map(\.id) == [1, 2])
        #expect(store.pullRequests.last?.role == .organization)
    }

    @Test("Só organização marcada: a fila vem da org, sem repositório marcado")
    @MainActor
    func organizationOnlyFillsQueue() async throws {
        let store = makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(
                pullRequests: [try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored)],
                organizationPullRequests: [
                    "pucpr-labs": [
                        try makePullRequest(id: 2, number: 7, repository: "pucpr-labs/infra", role: .organization)
                    ]
                ]
            ),
            settings: makeSettings(organizations: ["pucpr-labs"])
        )

        await store.refresh()

        #expect(store.pullRequests.map(\.id) == [2])
        #expect(store.pullRequestsOutcome.isFailed == false)
    }

    @Test("Erro na busca de uma org marca a fila como falha")
    @MainActor
    func organizationErrorFailsQueue() async throws {
        let store = makeStore(
            tokens: Self.bothTokens,
            github: FakeGitHubClient(error: FakeFailure()),
            settings: makeSettings(organizations: ["pucpr-labs"])
        )

        await store.refresh()

        #expect(store.pullRequestsOutcome.isFailed)
    }
}

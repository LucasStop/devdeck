@testable import DevDeck
import Foundation
import Testing

@MainActor
private func makeStore(
    tokens: [KeychainAccount: String],
    vercel: FakeVercelClient = FakeVercelClient(),
    github: FakeGitHubClient = FakeGitHubClient(),
    settings: SettingsStore = makeSettings()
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
}

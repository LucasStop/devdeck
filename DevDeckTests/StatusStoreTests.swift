@testable import DevDeck
import Foundation
import Testing

private struct FakeVercelClient: VercelClientProtocol {
    var projects: [VercelProject] = []
    var deploymentsByProject: [String: [Deployment]] = [:]
    var error: (any Error)?

    func fetchProjects(token: String) async throws -> [VercelProject] {
        if let error { throw error }
        return projects
    }

    func fetchDeployments(projectId: String, token: String, limit: Int) async throws -> [Deployment] {
        if let error { throw error }
        return deploymentsByProject[projectId] ?? []
    }
}

private struct FakeGitHubClient: GitHubClientProtocol {
    var pullRequests: [PullRequest] = []
    var error: (any Error)?

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if let error { throw error }
        return pullRequests
    }
}

private struct FakeFailure: Error {}

private let project = VercelProject(id: "prj_site", name: "site-pucpr")

private func makeDeployment(id: String, state: DeploymentState, createdAt: TimeInterval) throws -> Deployment {
    Deployment(
        id: id,
        projectId: project.id,
        projectName: project.name,
        state: state,
        branch: "main",
        createdAt: Date(timeIntervalSince1970: createdAt),
        url: try #require(URL(string: "https://example.test/\(id)"))
    )
}

@MainActor
private func makeStore(
    tokens: [KeychainAccount: String],
    vercel: FakeVercelClient = FakeVercelClient(),
    github: FakeGitHubClient = FakeGitHubClient()
) -> StatusStore {
    StatusStore(keychain: FakeKeychainStore(tokens), vercel: vercel, github: github)
}

@Suite("StatusStore")
struct StatusStoreTests {
    private static let bothTokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]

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

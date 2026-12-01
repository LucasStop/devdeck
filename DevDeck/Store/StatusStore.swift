import Foundation
import Observation

enum SourceOutcome<Value: Sendable>: Sendable {
    case notConfigured
    case loaded(Value)
    case failed

    var value: Value? {
        if case let .loaded(value) = self { return value }
        return nil
    }
}

@MainActor
@Observable
final class StatusStore {
    private static let deploymentsPerProject = 10

    private(set) var status: MenuBarStatus = .noData
    private(set) var deployments: [Deployment] = []
    private(set) var pullRequests: [PullRequest] = []

    private let keychain: any KeychainStore
    private let vercel: any VercelClientProtocol
    private let github: any GitHubClientProtocol

    init(keychain: any KeychainStore, vercel: any VercelClientProtocol, github: any GitHubClientProtocol) {
        self.keychain = keychain
        self.vercel = vercel
        self.github = github
    }

    func refresh() async {
        async let deploymentsResult = loadDeployments()
        async let pullRequestsResult = loadPullRequests()
        let deploymentsOutcome = await deploymentsResult
        let pullRequestsOutcome = await pullRequestsResult

        deployments = deploymentsOutcome.value ?? []
        pullRequests = pullRequestsOutcome.value ?? []
        status = Self.aggregate(deployments: deploymentsOutcome, pullRequests: pullRequestsOutcome)
    }

    /// Vermelho se o deploy mais recente de algum projeto falhou (mesmo com erro do GitHub);
    /// cinza se alguma fonte configurada falhou ou se não há deploy; verde caso contrário.
    static func aggregate(
        deployments: SourceOutcome<[Deployment]>,
        pullRequests: SourceOutcome<[PullRequest]>
    ) -> MenuBarStatus {
        let latest = latestPerProject(deployments.value ?? [])
        if latest.contains(where: { $0.state == .error }) {
            return .failed
        }
        if case .failed = deployments { return .noData }
        if case .failed = pullRequests { return .noData }
        return latest.isEmpty ? .noData : .ok
    }

    private static func latestPerProject(_ deployments: [Deployment]) -> [Deployment] {
        Dictionary(grouping: deployments, by: \.projectId)
            .values
            .compactMap { $0.max { $0.createdAt < $1.createdAt } }
    }

    private func loadDeployments() async -> SourceOutcome<[Deployment]> {
        do {
            guard let token = try keychain.read(for: .vercel) else { return .notConfigured }
            let client = vercel
            let limit = Self.deploymentsPerProject
            let projects = try await client.fetchProjects(token: token)
            let deployments = try await withThrowingTaskGroup(of: [Deployment].self) { group in
                for project in projects {
                    group.addTask {
                        try await client.fetchDeployments(projectId: project.id, token: token, limit: limit)
                    }
                }
                var all: [Deployment] = []
                for try await batch in group {
                    all += batch
                }
                return all
            }
            return .loaded(deployments)
        } catch {
            return .failed
        }
    }

    private func loadPullRequests() async -> SourceOutcome<[PullRequest]> {
        do {
            guard let token = try keychain.read(for: .github) else { return .notConfigured }
            return .loaded(try await github.fetchPullRequests(token: token))
        } catch {
            return .failed
        }
    }
}

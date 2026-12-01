import Foundation
import Observation

enum SourceOutcome<Value: Sendable>: Sendable {
    case notConfigured
    case loaded(Value)
    case failed(any Error)

    var value: Value? {
        if case let .loaded(value) = self { return value }
        return nil
    }

    var isNotConfigured: Bool {
        if case .notConfigured = self { return true }
        return false
    }

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

@MainActor
@Observable
final class StatusStore {
    private static let deploymentsPerProject = 10

    private(set) var status: MenuBarStatus = .noData
    private(set) var deploymentsOutcome: SourceOutcome<[Deployment]> = .notConfigured
    private(set) var pullRequestsOutcome: SourceOutcome<[PullRequest]> = .notConfigured
    private(set) var lastRefreshAt: Date?
    private(set) var isRefreshing = false

    var deployments: [Deployment] { deploymentsOutcome.value ?? [] }
    var pullRequests: [PullRequest] { pullRequestsOutcome.value ?? [] }

    private let keychain: any KeychainStore
    private let vercel: any VercelClientProtocol
    private let github: any GitHubClientProtocol
    private let settings: SettingsStore

    init(
        keychain: any KeychainStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        settings: SettingsStore
    ) {
        self.keychain = keychain
        self.vercel = vercel
        self.github = github
        self.settings = settings
    }

    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        async let deploymentsLoaded = loadDeployments()
        async let pullRequestsLoaded = loadPullRequests()
        let deploymentsResult = await deploymentsLoaded
        let pullRequestsResult = await pullRequestsLoaded

        deploymentsOutcome = deploymentsResult
        pullRequestsOutcome = pullRequestsResult
        status = Self.aggregate(deployments: deploymentsResult, pullRequests: pullRequestsResult)
        lastRefreshAt = Date()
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
        if deployments.isFailed || pullRequests.isFailed { return .noData }
        return latest.isEmpty ? .noData : .ok
    }

    /// Deploy mais recente de cada projeto. Usado pelo status e pelo popover.
    static func latestPerProject(_ deployments: [Deployment]) -> [Deployment] {
        Dictionary(grouping: deployments, by: \.projectId)
            .values
            .compactMap { $0.max { $0.createdAt < $1.createdAt } }
    }

    private func loadDeployments() async -> SourceOutcome<[Deployment]> {
        do {
            guard let token = try keychain.read(for: .vercel) else { return .notConfigured }
            let client = vercel
            let limit = Self.deploymentsPerProject
            let monitored = settings.monitoredProjectIds
            let projects = try await client.fetchProjects(token: token)
                .filter { monitored.isEmpty || monitored.contains($0.id) }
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
            return .failed(error)
        }
    }

    private func loadPullRequests() async -> SourceOutcome<[PullRequest]> {
        do {
            guard let token = try keychain.read(for: .github) else { return .notConfigured }
            return .loaded(try await github.fetchPullRequests(token: token))
        } catch {
            return .failed(error)
        }
    }
}

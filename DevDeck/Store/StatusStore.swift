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
    /// Linha expandida do popover (D06). Recarregada a cada `refresh()`.
    let expansion: ExpandedLineStore

    var deployments: [Deployment] { deploymentsOutcome.value ?? [] }
    var pullRequests: [PullRequest] { pullRequestsOutcome.value ?? [] }

    /// Lidos direto dos Ajustes: a aba mostra "nada marcado" logo após salvar, antes do próximo refresh.
    var markedProjectCount: Int { settings.monitoredProjectIds.count }
    var markedRepositoryCount: Int { settings.monitoredRepositories.count }
    var markedOrganizationCount: Int { settings.monitoredOrganizations.count }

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
        self.expansion = ExpandedLineStore(keychain: keychain, vercel: vercel, github: github, settings: settings)
    }

    func toggleExpanded(_ key: LineKey) async {
        await expansion.toggle(key, deployments: deployments, pullRequests: pullRequests)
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
        await expansion.refresh(deployments: deployments, pullRequests: pullRequests)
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
            let monitored = settings.monitoredProjectIds
            // Nada marcado: a fonte não busca nada e não conta para o ícone.
            guard !monitored.isEmpty else { return .loaded([]) }
            let client = vercel
            let limit = Self.deploymentsPerProject
            let teamId = settings.vercelTeamId
            let projects = try await client.fetchProjects(token: token, teamId: teamId)
                .filter { monitored.contains($0.id) }
            let deployments = try await withThrowingTaskGroup(of: [Deployment].self) { group in
                for project in projects {
                    group.addTask {
                        try await client.fetchDeployments(
                            projectId: project.id,
                            token: token,
                            teamId: teamId,
                            limit: limit
                        )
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
            let repositories = settings.monitoredRepositories
            let organizations = settings.monitoredOrganizations
            // Nada marcado em nenhuma das duas fontes: não busca nada.
            guard !repositories.isEmpty || !organizations.isEmpty else { return .loaded([]) }

            var pullRequests: [PullRequest] = []
            if !repositories.isEmpty {
                pullRequests += try await github.fetchPullRequests(token: token)
                    .filter { repositories.contains($0.repository) }
            }
            for login in organizations.sorted() {
                pullRequests += try await github.fetchOrganizationPullRequests(login: login, token: token)
            }
            return .loaded(Self.union(pullRequests))
        } catch {
            return .failed(error)
        }
    }

    /// Repos marcados + orgs marcadas, sem duplicar: o mesmo PR pode vir das duas buscas. Mais recente primeiro.
    static func union(_ pullRequests: [PullRequest]) -> [PullRequest] {
        var seen = Set<Int>()
        return pullRequests
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.updatedAt > $1.updatedAt }
    }
}

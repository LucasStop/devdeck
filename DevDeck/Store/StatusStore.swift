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

    var error: (any Error)? {
        if case let .failed(error) = self { return error }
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

/// Resultado da busca de uma conta. Erro de uma conta não apaga as outras.
struct AccountOutcome<Value: Sendable>: Sendable {
    let account: Account
    let outcome: SourceOutcome<Value>
    /// Partes da busca que falharam enquanto outras carregaram (ex.: uma organização sem acesso).
    /// A conta continua `loaded` com o que veio; o popover mostra um aviso por escopo.
    var partialErrors: [ScopedError] = []
}

/// Falha de uma parte da busca de uma conta, com o nome da parte (login da organização, "repositórios").
struct ScopedError: Sendable {
    let scope: String
    let error: any Error
}

@MainActor
@Observable
final class StatusStore {
    private static let deploymentsPerProject = 10

    private(set) var status: MenuBarStatus = .noData
    /// Agregado do serviço: notConfigured sem conta com token; failed se alguma conta falhou; senão loaded.
    private(set) var deploymentsOutcome: SourceOutcome<[Deployment]> = .notConfigured
    private(set) var pullRequestsOutcome: SourceOutcome<[PullRequest]> = .notConfigured
    /// Uma entrada por conta com token. O popover usa para avisar cada conta com erro.
    private(set) var deploymentAccounts: [AccountOutcome<[Deployment]>] = []
    private(set) var pullRequestAccounts: [AccountOutcome<[PullRequest]>] = []
    /// Dados de todas as contas que carregaram, sem duplicata.
    private(set) var deployments: [Deployment] = []
    private(set) var pullRequests: [PullRequest] = []
    private(set) var lastRefreshAt: Date?
    private var lastPullRequestsFetchAt: Date?
    /// Até quando a busca no GitHub (PRs e workflows) fica parada por limite de taxa (vale também para Recarregar e agendador).
    var pullRequestsBackoff = GitHubBackoff()
    /// Execuções em andamento (aba Workflows, US-07), somadas entre as contas. Ver `StatusStore+Workflows.swift`.
    var workflowRuns: [WorkflowRun] = []
    var workflowAccounts: [AccountOutcome<[WorkflowRun]>] = []
    var lastWorkflowsFetchAt: Date?
    /// ETag e última lista por conta e repositório, para o 304 reaproveitar a lista.
    var workflowCache: [String: WorkflowCacheEntry] = [:]
    private(set) var isRefreshing = false
    /// Linha expandida do popover (D06). Recarregada a cada `refresh()`.
    let expansion: ExpandedLineStore

    /// Lidos direto dos Ajustes, somados entre as contas: a aba mostra "nada marcado" logo após salvar.
    var markedProjectCount: Int { markedCount(.vercel) { $0.projectIds.count } }
    var markedRepositoryCount: Int { markedCount(.github) { $0.repositories.count } }
    var markedOrganizationCount: Int { markedCount(.github) { $0.organizations.count } }

    let keychain: any KeychainStore
    private let vercel: any VercelClientProtocol
    let github: any GitHubClientProtocol
    let settings: SettingsStore
    private let notifications: any NotificationPosting
    private var failureTracker = DeployFailureTracker()

    init(
        keychain: any KeychainStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        settings: SettingsStore,
        notifications: any NotificationPosting = NoopNotificationService()
    ) {
        self.keychain = keychain
        self.vercel = vercel
        self.github = github
        self.settings = settings
        self.notifications = notifications
        self.expansion = ExpandedLineStore(keychain: keychain, vercel: vercel, github: github, settings: settings)
    }

    /// Rótulo da conta na linha, só quando o serviço tem 2+ contas. Com uma conta não há o que distinguir.
    func sharedAccountLabel(for accountId: UUID?, service: AccountService) -> String? {
        guard let accountId, settings.accounts(for: service).count >= 2 else { return nil }
        return settings.account(id: accountId)?.label
    }

    func toggleExpanded(_ key: LineKey) async {
        await expansion.toggle(key, deployments: deployments, pullRequests: pullRequests)
    }

    /// `reusingPullRequestsWithin`: se a última busca de PRs for mais recente que isso (e tiver dado certo),
    /// reaproveita o resultado. A busca do GitHub tem limite de 30 por minuto; o refresh rápido do popover
    /// aberto atualiza só os deploys. Agendador e botões chamam sem janela e sempre buscam.
    func refresh(reusingPullRequestsWithin window: TimeInterval = 0) async {
        isRefreshing = true
        defer { isRefreshing = false }

        let backedOff = pullRequestsBackoff.isActive
        let recentlyFetched = window > 0 && !pullRequestsOutcome.isFailed
            && lastPullRequestsFetchAt.map { Date().timeIntervalSince($0) < window } == true
        let reusePullRequests = !pullRequestAccounts.isEmpty && (backedOff || recentlyFetched)
        async let deploymentsLoaded = loadDeployments()
        let deploymentResults = await deploymentsLoaded
        let pullRequestResults: [AccountOutcome<[PullRequest]>]
        if reusePullRequests {
            pullRequestResults = pullRequestAccounts
        } else {
            pullRequestResults = await loadPullRequests()
            lastPullRequestsFetchAt = Date()
            pullRequestsBackoff.record(errors: pullRequestResults.flatMap {
                ($0.outcome.error.map { [$0] } ?? []) + $0.partialErrors.map(\.error)
            })
        }

        deploymentAccounts = deploymentResults
        pullRequestAccounts = pullRequestResults
        deploymentsOutcome = Self.aggregate(deploymentResults, merge: Self.uniqueDeployments)
        pullRequestsOutcome = Self.aggregate(pullRequestResults, merge: Self.union)
        deployments = Self.uniqueDeployments(Self.loaded(deploymentResults))
        pullRequests = Self.union(Self.loaded(pullRequestResults))
        status = Self.aggregate(
            loadedDeployments: deployments,
            deploymentsFailed: deploymentsOutcome.isFailed,
            pullRequestsFailed: pullRequestsOutcome.isFailed
        )
        lastRefreshAt = Date()
        if deploymentResults.contains(where: { $0.outcome.value != nil }) {
            let newlyFailed = failureTracker.record(deployments)
            if settings.notifyOnFailure {
                for deployment in newlyFailed {
                    await notifications.notifyDeployFailed(deployment)
                }
            }
        }
        await expansion.refresh(deployments: deployments, pullRequests: pullRequests)
    }

    /// Espera entre refreshes com o popover aberto: 15 s, ou o que falta do backoff do GitHub.
    var liveRefreshDelay: TimeInterval { max(15, pullRequestsBackoff.remaining) }

    private func markedCount(_ service: AccountService, _ count: (AccountSelection) -> Int) -> Int {
        settings.accounts(for: service).reduce(0) { $0 + count(settings.selection(for: $1.id)) }
    }

    /// Conta com token e seleção já lidas. A busca roda fora do ator principal, com só estes dados.
    struct AccountJob: Sendable {
        let account: Account
        let token: String
        let selection: AccountSelection
    }

    /// Contas com token. Conta sem token fica de fora; erro ao ler o Keychain vira falha só dessa conta.
    func connectedAccounts(
        _ service: AccountService
    ) -> (jobs: [AccountJob], readFailures: [(account: Account, error: any Error)]) {
        var jobs: [AccountJob] = []
        var readFailures: [(account: Account, error: any Error)] = []
        for account in settings.accounts(for: service) {
            do {
                guard let token = try keychain.read(for: account.keychainAccount) else { continue }
                jobs.append(AccountJob(
                    account: account,
                    token: token,
                    selection: settings.selection(for: account.id)
                ))
            } catch {
                readFailures.append((account, error))
            }
        }
        return (jobs, readFailures)
    }

    private func loadDeployments() async -> [AccountOutcome<[Deployment]>] {
        let accounts = settings.accounts(for: .vercel)
        let (jobs, readFailures) = connectedAccounts(.vercel)
        let client = vercel
        let limit = Self.deploymentsPerProject
        let fetched = await withTaskGroup(of: AccountOutcome<[Deployment]>.self) { group in
            for job in jobs {
                group.addTask { await Self.deployments(for: job, client: client, limit: limit) }
            }
            var results: [AccountOutcome<[Deployment]>] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
        let failures = readFailures.map {
            AccountOutcome<[Deployment]>(account: $0.account, outcome: .failed($0.error))
        }
        return Self.inAccountOrder(fetched + failures, accounts)
    }

    private func loadPullRequests() async -> [AccountOutcome<[PullRequest]>] {
        let accounts = settings.accounts(for: .github)
        let (jobs, readFailures) = connectedAccounts(.github)
        let client = github
        let fetched = await withTaskGroup(of: AccountOutcome<[PullRequest]>.self) { group in
            for job in jobs {
                group.addTask { await Self.pullRequests(for: job, client: client) }
            }
            var results: [AccountOutcome<[PullRequest]>] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
        let failures = readFailures.map {
            AccountOutcome<[PullRequest]>(account: $0.account, outcome: .failed($0.error))
        }
        return Self.inAccountOrder(fetched + failures, accounts)
    }

    nonisolated private static func deployments(
        for job: AccountJob,
        client: any VercelClientProtocol,
        limit: Int
    ) async -> AccountOutcome<[Deployment]> {
        let monitored = job.selection.projectIds
        // Nada marcado: a conta não busca nada e não conta para o ícone.
        guard !monitored.isEmpty else {
            return AccountOutcome(account: job.account, outcome: .loaded([]))
        }
        let teamId = job.selection.teamId
        do {
            let projects = try await client.fetchProjects(token: job.token, teamId: teamId)
                .filter { monitored.contains($0.id) }
            let deployments = try await withThrowingTaskGroup(of: [Deployment].self) { group in
                for project in projects {
                    group.addTask {
                        try await client.fetchDeployments(
                            projectId: project.id,
                            token: job.token,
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
            let tagged = deployments.map { deployment in
                var copy = deployment
                copy.accountId = job.account.id
                return copy
            }
            return AccountOutcome(account: job.account, outcome: .loaded(tagged))
        } catch {
            return AccountOutcome(account: job.account, outcome: .failed(error))
        }
    }

    /// Uma query por organização marcada: `org:` com vários valores não é garantido como OR na busca.
    nonisolated private static func pullRequests(
        for job: AccountJob,
        client: any GitHubClientProtocol
    ) async -> AccountOutcome<[PullRequest]> {
        let repositories = job.selection.repositories
        let organizations = job.selection.organizations
        // Nada marcado em nenhuma das duas fontes: não busca nada.
        guard !repositories.isEmpty || !organizations.isEmpty else {
            return AccountOutcome(account: job.account, outcome: .loaded([]))
        }
        // Cada fonte (busca dos repositórios e uma por organização) falha sozinha: o erro de uma org
        // não apaga os PRs das outras fontes. Só falha a conta se nenhuma fonte carregou.
        var pullRequests: [PullRequest] = []
        var partialErrors: [ScopedError] = []
        var loadedSources = 0
        if !repositories.isEmpty {
            do {
                pullRequests += try await client.fetchPullRequests(token: job.token)
                    .filter { repositories.contains($0.repository) }
                loadedSources += 1
            } catch {
                partialErrors.append(ScopedError(scope: "repositórios", error: error))
            }
        }
        for login in organizations.sorted() {
            do {
                pullRequests += try await client.fetchOrganizationPullRequests(login: login, token: job.token)
                loadedSources += 1
            } catch {
                partialErrors.append(ScopedError(scope: login, error: error))
            }
        }
        if loadedSources == 0, let first = partialErrors.first {
            return AccountOutcome(account: job.account, outcome: .failed(first.error))
        }
        let tagged = pullRequests.map { pullRequest in
            var copy = pullRequest
            copy.accountId = job.account.id
            return copy
        }
        return AccountOutcome(account: job.account, outcome: .loaded(tagged), partialErrors: partialErrors)
    }

    /// Ordem da lista de contas, para o aviso por conta sair sempre na mesma ordem.
    static func inAccountOrder<Element: Sendable>(
        _ results: [AccountOutcome<[Element]>],
        _ accounts: [Account]
    ) -> [AccountOutcome<[Element]>] {
        let position = Dictionary(uniqueKeysWithValues: accounts.enumerated().map { ($1.id, $0) })
        return results.sorted { (position[$0.account.id] ?? 0) < (position[$1.account.id] ?? 0) }
    }
}

extension StatusStore {
    /// Vermelho se o deploy mais recente de algum projeto falhou, em qualquer conta (mesmo com erro de outra fonte);
    /// cinza se alguma fonte configurada falhou ou se não há deploy; verde caso contrário.
    static func aggregate(
        loadedDeployments: [Deployment],
        deploymentsFailed: Bool,
        pullRequestsFailed: Bool
    ) -> MenuBarStatus {
        let latest = latestPerProject(loadedDeployments)
        if latest.contains(where: { $0.state == .error }) {
            return .failed
        }
        if deploymentsFailed || pullRequestsFailed { return .noData }
        return latest.isEmpty ? .noData : .ok
    }

    /// Deploy mais recente de cada projeto. Usado pelo status e pelo popover.
    static func latestPerProject(_ deployments: [Deployment]) -> [Deployment] {
        Dictionary(grouping: deployments, by: \.projectId)
            .values
            .compactMap { $0.max { $0.createdAt < $1.createdAt } }
    }

    /// Repos e orgs marcados de todas as contas, sem duplicar: o mesmo PR pode vir de duas buscas ou de duas contas.
    static func union(_ pullRequests: [PullRequest]) -> [PullRequest] {
        var seen = Set<URL>()
        return pullRequests
            .filter { seen.insert($0.url).inserted }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Mesmo deploy visto por duas contas (time compartilhado) conta uma vez.
    static func uniqueDeployments(_ deployments: [Deployment]) -> [Deployment] {
        var seen = Set<String>()
        return deployments.filter { seen.insert($0.id).inserted }
    }

    /// Agregado do serviço: sem conta com token, notConfigured; se alguma conta falhou, failed; senão o que carregou.
    static func aggregate<Element: Sendable>(
        _ accounts: [AccountOutcome<[Element]>],
        merge: ([Element]) -> [Element]
    ) -> SourceOutcome<[Element]> {
        guard !accounts.isEmpty else { return .notConfigured }
        if let failure = accounts.compactMap({ $0.outcome.error }).first {
            return .failed(failure)
        }
        return .loaded(merge(loaded(accounts)))
    }

    /// Dados de todas as contas que carregaram, num único array.
    static func loaded<Element: Sendable>(_ accounts: [AccountOutcome<[Element]>]) -> [Element] {
        accounts.flatMap { $0.outcome.value ?? [] }
    }
}

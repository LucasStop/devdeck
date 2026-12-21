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
    static let deploymentsPerProject = 10

    private(set) var status: MenuBarStatus = .noData
    /// Agregado do serviço: notConfigured sem conta com token; failed se alguma conta falhou; senão loaded.
    private(set) var deploymentsOutcome: SourceOutcome<[Deployment]> = .notConfigured
    private(set) var pullRequestsOutcome: SourceOutcome<[PullRequest]> = .notConfigured
    /// Uma entrada por conta com token. O popover usa para avisar cada conta com erro.
    private(set) var deploymentAccounts: [AccountOutcome<[Deployment]>] = []
    private(set) var pullRequestAccounts: [AccountOutcome<[PullRequest]>] = []
    private(set) var buildsOutcome: SourceOutcome<[EASBuild]> = .notConfigured
    private(set) var buildAccounts: [AccountOutcome<[EASBuild]>] = []
    private(set) var builds: [EASBuild] = []
    private(set) var servers: [ServerStatus] = []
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
    /// Servidores fixados abertos. Aqui (e não só nos Ajustes) para o popover redesenhar ao clicar no alfinete.
    private(set) var pinnedServers: Set<UUID> = []

    /// Lidos direto dos Ajustes, somados entre as contas: a aba mostra "nada marcado" logo após salvar.
    var markedProjectCount: Int { markedCount(.vercel) { $0.projectIds.count } }
    var markedBuildProjectCount: Int { markedCount(.eas) { $0.projectIds.count } }
    var markedRepositoryCount: Int { markedCount(.github) { $0.repositories.count } }
    var markedOrganizationCount: Int { markedCount(.github) { $0.organizations.count } }

    let keychain: any KeychainStore
    let vercel: any VercelClientProtocol
    let github: any GitHubClientProtocol
    let eas: any EASClientProtocol
    let healthChecker: any HTTPHealthChecking
    let history: ServerHistory
    let sftpChecker: any SFTPHealthChecking
    var sftpAttempts: [UUID: SFTPAttempt] = [:]
    let sshRunner: any SSHCommandRunning
    var sshAttempts: [UUID: SSHAttempt] = [:]
    var serverMetrics: [UUID: ServerMetricsState] = [:]
    let settings: SettingsStore
    private let notifications: any NotificationPosting
    private var failureTracker = DeployFailureTracker()
    private var buildFailureTracker = DeployFailureTracker()

    init(
        keychain: any KeychainStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        settings: SettingsStore,
        notifications: any NotificationPosting = NoopNotificationService(),
        eas: any EASClientProtocol = EASClient(),
        healthChecker: any HTTPHealthChecking = HTTPHealthChecker(),
        history: ServerHistory = ServerHistory(),
        sftpChecker: any SFTPHealthChecking = SFTPHealthChecker(),
        sshRunner: any SSHCommandRunning = SSHCommandRunner()
    ) {
        self.sshRunner = sshRunner
        self.sftpChecker = sftpChecker
        self.eas = eas
        self.healthChecker = healthChecker
        self.history = history
        self.keychain = keychain
        self.vercel = vercel
        self.github = github
        self.settings = settings
        self.pinnedServers = settings.pinnedServers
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
        await loadMetrics()
    }

    func togglePin(_ serverId: UUID) async {
        pinnedServers.formSymmetricDifference([serverId])
        settings.pinnedServers = pinnedServers
        await loadMetrics(includePinned: true)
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
        async let buildsLoaded = loadBuilds()
        async let serversChecked = checkServers(reusingWithin: window)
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

        let buildResults = await buildsLoaded
        buildAccounts = buildResults
        buildsOutcome = Self.aggregate(buildResults, merge: Self.uniqueBuilds)
        builds = Self.uniqueBuilds(Self.loaded(buildResults))
        servers = await serversChecked
        deploymentAccounts = deploymentResults
        pullRequestAccounts = pullRequestResults
        deploymentsOutcome = Self.aggregate(deploymentResults, merge: Self.uniqueDeployments)
        pullRequestsOutcome = Self.aggregate(pullRequestResults, merge: Self.union)
        deployments = Self.uniqueDeployments(Self.loaded(deploymentResults))
        pullRequests = Self.union(Self.loaded(pullRequestResults))
        status = Self.aggregate(
            loadedDeployments: deployments,
            deploymentsFailed: deploymentsOutcome.isFailed,
            pullRequestsFailed: pullRequestsOutcome.isFailed,
            loadedBuilds: builds,
            buildsFailed: buildsOutcome.isFailed,
            serversUp: servers.map(\.isUp)
        )
        lastRefreshAt = Date()
        await notifyNewFailures(deploymentResults, buildResults)
        await expansion.refresh(deployments: deployments, pullRequests: pullRequests)
        // Janela > 0 é o popover aberto; o agendador em segundo plano não conecta nos fixados.
        await loadMetrics(includePinned: window > 0)
    }

    /// Deploys e builds que passaram a falhar. Só avança o baseline quando alguma conta trouxe dados.
    private func notifyNewFailures(
        _ deploymentResults: [AccountOutcome<[Deployment]>],
        _ buildResults: [AccountOutcome<[EASBuild]>]
    ) async {
        if deploymentResults.contains(where: { $0.outcome.value != nil }) {
            let newlyFailed = failureTracker.record(deployments)
            if settings.notifyOnFailure {
                for deployment in newlyFailed
                where !settings.isMuted(.vercel(id: deployment.projectId, name: deployment.projectName)) {
                    await notifications.notifyDeployFailed(deployment)
                }
            }
        }
        if buildResults.contains(where: { $0.outcome.value != nil }) {
            let newlyFailed = buildFailureTracker.record(builds) { $0.state == .errored }
            if settings.notifyOnFailure {
                for build in newlyFailed where !settings.isMuted(.eas(id: build.project.id, name: build.project.name)) {
                    await notifications.notifyBuildFailed(build)
                }
            }
        }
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

    /// Ordem da lista de contas, para o aviso por conta sair sempre na mesma ordem.
    static func inAccountOrder<Element: Sendable>(
        _ results: [AccountOutcome<[Element]>],
        _ accounts: [Account]
    ) -> [AccountOutcome<[Element]>] {
        let position = Dictionary(uniqueKeysWithValues: accounts.enumerated().map { ($1.id, $0) })
        return results.sorted { (position[$0.account.id] ?? 0) < (position[$1.account.id] ?? 0) }
    }
}

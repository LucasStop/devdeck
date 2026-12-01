import Foundation

enum DeploymentTone: Equatable, Sendable {
    case success
    case failure
    case progress
    case neutral
}

/// Estado do deploy como texto e glifo: a cor nunca é o único sinal.
enum DeploymentPresentation {
    static func label(for state: DeploymentState) -> String {
        switch state {
        case .ready: "Pronto"
        case .error: "Falhou no build"
        case .building, .initializing: "Construindo"
        case .queued: "Na fila"
        case .canceled: "Cancelado"
        case .unknown: "Estado desconhecido"
        }
    }

    static func symbolName(for state: DeploymentState) -> String {
        switch state {
        case .ready: "checkmark"
        case .error: "xmark"
        case .building, .initializing, .queued: "circle.lefthalf.filled"
        case .canceled: "minus"
        case .unknown: "questionmark"
        }
    }

    static func tone(for state: DeploymentState) -> DeploymentTone {
        switch state {
        case .ready: .success
        case .error: .failure
        case .building, .initializing, .queued: .progress
        case .canceled, .unknown: .neutral
        }
    }
}

enum RelativeTime {
    static func label(since date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "agora" }
        let minutes = seconds / 60
        if minutes < 60 { return "há \(minutes) min" }
        let hours = minutes / 60
        if hours < 24 { return "há \(hours) h" }
        let days = hours / 24
        return days == 1 ? "ontem" : "há \(days) d"
    }
}

/// Mensagem de erro de uma fonte. Sempre diz o que houve e o que fazer (DESIGN.md, estado de erro).
enum SourceFailureMessage {
    static func text(resource: String, tokenOwner: String, error: any Error) -> String {
        let head = statusCode(for: error).map { "Não deu para buscar \(resource) (\($0))." }
            ?? "Não deu para buscar \(resource)."
        let tail = (error as? APIError) == .unauthorized
            ? "O token \(tokenOwner) expirou ou foi revogado."
            : "Tente de novo em instantes."
        return "\(head) \(tail)"
    }

    private static func statusCode(for error: any Error) -> Int? {
        guard let apiError = error as? APIError else { return nil }
        switch apiError {
        case .unauthorized: return 401
        case .forbidden: return 403
        case .rateLimited: return 429
        case let .serverError(statusCode: code): return code
        case let .httpError(statusCode: code): return code
        default: return nil
        }
    }
}

/// Aba do popover. A busca e a lista são de uma aba só.
enum PopoverTab: Hashable, CaseIterable, Sendable {
    case vercel
    case github
}

enum SourceSection<Row: Equatable & Sendable>: Equatable, Sendable {
    case notConfigured
    case nothingMarked
    case failed(message: String)
    case empty
    case noMatch
    case rows([Row])
}

struct DeploymentRow: Identifiable, Equatable, Sendable {
    let id: String
    let projectName: String
    let branch: String
    let detail: String
    let symbolName: String
    let tone: DeploymentTone
    let timeLabel: String
    let url: URL
}

struct PullRequestRow: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let repository: String
    let detail: String
    let timeLabel: String
    let url: URL
}

/// Monta o popover a partir do snapshot do `StatusStore`. Não chama API: só lê o estado já buscado.
@MainActor
final class PopoverViewModel {
    private let store: StatusStore
    private let opener: any URLOpening
    private let now: Date

    init(store: StatusStore, opener: any URLOpening, now: Date) {
        self.store = store
        self.opener = opener
        self.now = now
    }

    var isUnconfigured: Bool {
        store.deploymentsOutcome.isNotConfigured && store.pullRequestsOutcome.isNotConfigured
    }

    var isRefreshing: Bool { store.isRefreshing }

    /// Contagem da aba (sem busca): deploys mais recentes dos projetos marcados.
    var deploymentCount: Int { Self.deploymentRows(store.deployments, now: now).count }

    /// Contagem da aba (sem busca): PRs dos repositórios marcados.
    var pullRequestCount: Int { Self.pullRequestRows(store.pullRequests, now: now).count }

    func deploymentSection(matching query: String) -> SourceSection<DeploymentRow> {
        if store.markedProjectCount == 0, !store.deploymentsOutcome.isNotConfigured { return .nothingMarked }
        switch store.deploymentsOutcome {
        case .notConfigured:
            return .notConfigured
        case let .failed(error):
            return .failed(message: SourceFailureMessage.text(
                resource: "os deploys",
                tokenOwner: "da Vercel",
                error: error
            ))
        case let .loaded(deployments):
            return Self.section(
                Self.deploymentRows(deployments, now: now),
                query: query,
                fields: { [$0.projectName, $0.branch] }
            )
        }
    }

    func pullRequestSection(matching query: String) -> SourceSection<PullRequestRow> {
        let nothingMarked = store.markedRepositoryCount == 0 && store.markedOrganizationCount == 0
        if nothingMarked, !store.pullRequestsOutcome.isNotConfigured { return .nothingMarked }
        switch store.pullRequestsOutcome {
        case .notConfigured:
            return .notConfigured
        case let .failed(error):
            return .failed(message: SourceFailureMessage.text(
                resource: "os PRs",
                tokenOwner: "do GitHub",
                error: error
            ))
        case let .loaded(pullRequests):
            return Self.section(
                Self.pullRequestRows(pullRequests, now: now),
                query: query,
                fields: { [$0.title, $0.repository] }
            )
        }
    }

    var footerText: String {
        guard let lastRefreshAt = store.lastRefreshAt else {
            return store.isRefreshing ? "Consultando…" : "Ainda não consultado"
        }
        let label = RelativeTime.label(since: lastRefreshAt, now: now)
        let hasFailure = store.deploymentsOutcome.isFailed || store.pullRequestsOutcome.isFailed
        return hasFailure ? "Última consulta \(label)" : "Atualizado \(label)"
    }

    func open(_ url: URL) {
        opener.open(url)
    }

    func isExpanded(_ key: LineKey) -> Bool {
        store.expansion.expanded == key
    }

    func toggleExpanded(_ key: LineKey) async {
        await store.toggleExpanded(key)
    }

    /// Área expandida de uma linha. nil se a linha saiu do snapshot.
    func lineDetail(for key: LineKey) -> LineDetail? {
        switch key {
        case let .deployment(id): deploymentDetail(id: id)
        case .pullRequest: pullRequestDetail()
        }
    }

    /// Linha do tempo do deploy expandido. nil se o deploy saiu do snapshot.
    func deploymentDetail(id: String) -> LineDetail? {
        guard let deployment = store.deployments.first(where: { $0.id == id }) else { return nil }
        return DeploymentTimeline.make(
            deployment: deployment,
            fineStages: store.expansion.buildStages,
            averageDuration: DeploymentTimeline.averageReadyDuration(
                projectId: deployment.projectId,
                in: store.deployments
            ),
            now: now
        )
    }

    /// Checks do PR expandido. Carregando e falha viram texto; sem detalhe de erro (DESIGN.md, estado de erro).
    func pullRequestDetail() -> LineDetail {
        switch store.expansion.checks {
        case nil:
            LineDetail(headline: "Carregando checks…", steps: [])
        case .notConfigured?, .failed?:
            LineDetail(headline: "Não deu para buscar os checks.", steps: [])
        case let .loaded(runs)?:
            ChecksSummary.make(runs: runs, now: now)
        }
    }

    /// Busca case-insensitive nos campos da linha. Consulta vazia devolve tudo.
    private static func section<Row: Equatable & Sendable>(
        _ rows: [Row],
        query: String,
        fields: (Row) -> [String]
    ) -> SourceSection<Row> {
        if rows.isEmpty { return .empty }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = term.isEmpty
            ? rows
            : rows.filter { row in fields(row).contains { $0.localizedCaseInsensitiveContains(term) } }
        return matches.isEmpty ? .noMatch : .rows(matches)
    }

    private static func deploymentRows(_ deployments: [Deployment], now: Date) -> [DeploymentRow] {
        StatusStore.latestPerProject(deployments)
            .sorted { $0.createdAt > $1.createdAt }
            .map { deployment in
                DeploymentRow(
                    id: deployment.id,
                    projectName: deployment.projectName,
                    branch: deployment.branch,
                    detail: "\(deployment.branch) · \(DeploymentPresentation.label(for: deployment.state))",
                    symbolName: DeploymentPresentation.symbolName(for: deployment.state),
                    tone: DeploymentPresentation.tone(for: deployment.state),
                    timeLabel: RelativeTime.label(since: deployment.createdAt, now: now),
                    url: deployment.url
                )
            }
    }

    private static func pullRequestRows(_ pullRequests: [PullRequest], now: Date) -> [PullRequestRow] {
        pullRequests.map { pullRequest in
            let role: String? = switch pullRequest.role {
            case .authored: "seu"
            case .reviewRequested: "revisão pedida"
            case .organization: nil
            }
            let parts = ["\(pullRequest.repository) #\(pullRequest.number)", role].compactMap(\.self)
            return PullRequestRow(
                id: pullRequest.id,
                title: pullRequest.title,
                repository: pullRequest.repository,
                detail: parts.joined(separator: " · "),
                timeLabel: RelativeTime.label(since: pullRequest.updatedAt, now: now),
                url: pullRequest.url
            )
        }
    }
}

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

enum SourceSection<Row: Equatable & Sendable>: Equatable, Sendable {
    case notConfigured
    case failed(message: String)
    case empty
    case rows([Row])
}

struct DeploymentRow: Identifiable, Equatable, Sendable {
    let id: String
    let projectName: String
    let detail: String
    let symbolName: String
    let tone: DeploymentTone
    let timeLabel: String
    let url: URL
}

struct PullRequestRow: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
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

    var deploymentSection: SourceSection<DeploymentRow> {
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
            if deployments.isEmpty { return .empty }
            return .rows(deploymentRows(deployments))
        }
    }

    var pullRequestSection: SourceSection<PullRequestRow> {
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
            if pullRequests.isEmpty { return .empty }
            return .rows(pullRequestRows(pullRequests))
        }
    }

    /// "2 seus · 1 revisão", só quando há PRs carregados.
    var pullRequestSummary: String? {
        let pullRequests = store.pullRequests
        guard !pullRequests.isEmpty else { return nil }
        let authored = pullRequests.filter { $0.role == .authored }.count
        let review = pullRequests.count - authored
        let authoredWord = authored == 1 ? "seu" : "seus"
        let reviewWord = review == 1 ? "revisão" : "revisões"
        return "\(authored) \(authoredWord) · \(review) \(reviewWord)"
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

    private func deploymentRows(_ deployments: [Deployment]) -> [DeploymentRow] {
        StatusStore.latestPerProject(deployments)
            .sorted { $0.createdAt > $1.createdAt }
            .map { deployment in
                DeploymentRow(
                    id: deployment.id,
                    projectName: deployment.projectName,
                    detail: "\(deployment.branch) · \(DeploymentPresentation.label(for: deployment.state))",
                    symbolName: DeploymentPresentation.symbolName(for: deployment.state),
                    tone: DeploymentPresentation.tone(for: deployment.state),
                    timeLabel: RelativeTime.label(since: deployment.createdAt, now: now),
                    url: deployment.url
                )
            }
    }

    private func pullRequestRows(_ pullRequests: [PullRequest]) -> [PullRequestRow] {
        pullRequests.map { pullRequest in
            let role = pullRequest.role == .authored ? "seu" : "revisão pedida"
            return PullRequestRow(
                id: pullRequest.id,
                title: pullRequest.title,
                detail: "\(pullRequest.repository) #\(pullRequest.number) · \(role)",
                timeLabel: RelativeTime.label(since: pullRequest.updatedAt, now: now),
                url: pullRequest.url
            )
        }
    }
}

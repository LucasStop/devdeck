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
        return "\(head) \(tail(tokenOwner: tokenOwner, error: error))"
    }

    /// Texto de uma parte da busca que falhou enquanto as outras carregaram (ex.: uma organização).
    static func partialText(scope: String, error: any Error) -> String {
        let head = statusCode(for: error).map { "\(scope): não deu para buscar (\($0))." }
            ?? "\(scope): não deu para buscar."
        return "\(head) \(tail(tokenOwner: "do GitHub", error: error))"
    }

    /// Só o que ajuda: permissão e token pedem uma ação do usuário, o resto pede tempo.
    private static func tail(tokenOwner: String, error: any Error) -> String {
        switch error as? APIError {
        case .unauthorized?:
            return "O token \(tokenOwner) expirou ou foi revogado."
        case .accessDenied?:
            return "O token \(tokenOwner) não tem acesso (SSO ou política da organização). "
                + "Autorize o token na organização ou gere outro."
        case .rateLimited?:
            return "O limite de uso \(tokenOwner) foi atingido. O app tenta de novo sozinho."
        default:
            return "Tente de novo em instantes."
        }
    }

    private static func statusCode(for error: any Error) -> Int? {
        guard let apiError = error as? APIError else { return nil }
        switch apiError {
        case .unauthorized: return 401
        case .forbidden, .accessDenied: return 403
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
    case workflows
    case eas
    case servers
}

enum SourceSection<Row: Equatable & Sendable>: Equatable, Sendable {
    case notConfigured
    case nothingMarked
    /// Primeira busca ainda em andamento (aba Workflows, que só busca ao abrir).
    case loading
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
    let store: StatusStore
    private let opener: any URLOpening
    let now: Date

    init(store: StatusStore, opener: any URLOpening, now: Date) {
        self.store = store
        self.opener = opener
        self.now = now
    }

    var isUnconfigured: Bool {
        store.deploymentsOutcome.isNotConfigured && store.pullRequestsOutcome.isNotConfigured
            && store.buildsOutcome.isNotConfigured && !store.hasServers
    }

    var isRefreshing: Bool { store.isRefreshing }

    /// Contagem da aba (sem busca): deploys mais recentes dos projetos marcados, de todas as contas.
    var deploymentCount: Int { deploymentRows(store.deployments).count }

    /// Contagem da aba (sem busca): PRs dos repositórios e orgs marcados, de todas as contas.
    var pullRequestCount: Int { pullRequestRows(store.pullRequests).count }

    func deploymentSection(matching query: String) -> SourceSection<DeploymentRow> {
        if store.markedProjectCount == 0, !store.deploymentsOutcome.isNotConfigured { return .nothingMarked }
        if store.deploymentsOutcome.isNotConfigured { return .notConfigured }
        // Só falhou se nenhuma conta trouxe dados; com dados de outra conta, o erro vai como aviso.
        if store.deploymentAccounts.allSatisfy({ $0.outcome.isFailed }) {
            return .failed(message: failureMessages(
                store.deploymentAccounts,
                service: .vercel,
                resource: "os deploys",
                tokenOwner: "da Vercel"
            ).joined(separator: "\n"))
        }
        return Self.section(
            deploymentRows(store.deployments),
            query: query,
            fields: { [$0.projectName, $0.branch] }
        )
    }

    func pullRequestSection(matching query: String) -> SourceSection<PullRequestRow> {
        let nothingMarked = store.markedRepositoryCount == 0 && store.markedOrganizationCount == 0
        if nothingMarked, !store.pullRequestsOutcome.isNotConfigured { return .nothingMarked }
        if store.pullRequestsOutcome.isNotConfigured { return .notConfigured }
        if store.pullRequestAccounts.allSatisfy({ $0.outcome.isFailed }) {
            return .failed(message: failureMessages(
                store.pullRequestAccounts,
                service: .github,
                resource: "os PRs",
                tokenOwner: "do GitHub"
            ).joined(separator: "\n"))
        }
        return Self.section(
            pullRequestRows(store.pullRequests),
            query: query,
            fields: { [$0.title, $0.repository] }
        )
    }

    /// Avisos por conta com erro, quando outras contas do serviço trouxeram dados.
    /// Com todas com erro, a seção mostra o erro no lugar da lista.
    func accountWarnings(for tab: PopoverTab) -> [String] {
        switch tab {
        case .vercel:
            guard !store.deploymentAccounts.allSatisfy({ $0.outcome.isFailed }) else { return [] }
            return failureMessages(
                store.deploymentAccounts,
                service: .vercel,
                resource: "os deploys",
                tokenOwner: "da Vercel"
            ) + partialMessages(store.deploymentAccounts, service: .vercel)
        case .github:
            guard !store.pullRequestAccounts.allSatisfy({ $0.outcome.isFailed }) else { return [] }
            return failureMessages(
                store.pullRequestAccounts,
                service: .github,
                resource: "os PRs",
                tokenOwner: "do GitHub"
            ) + partialMessages(store.pullRequestAccounts, service: .github)
        case .workflows:
            return workflowWarnings()
        case .eas:
            return buildWarnings()
        case .servers:
            return []
        }
    }

    var footerText: String {
        guard let lastRefreshAt = store.lastRefreshAt else {
            return store.isRefreshing ? "Consultando…" : "Ainda não consultado"
        }
        let label = RelativeTime.label(since: lastRefreshAt, now: now)
        let hasFailure = store.deploymentsOutcome.isFailed || store.pullRequestsOutcome.isFailed
            || store.buildsOutcome.isFailed
        return hasFailure ? "Última consulta \(label)" : "Atualizado \(label)"
    }

    func open(_ url: URL) {
        opener.open(url)
    }

    /// Linhas que a aba ocupa, para decidir se a lista precisa rolar. Aviso ou vazio conta 1;
    /// linha expandida conta como 4 a mais.
    func listUnits(for tab: PopoverTab, query: String) -> Int {
        let rows: Int = switch tab {
        case .vercel:
            if case let .rows(items) = deploymentSection(matching: query) { items.count } else { 1 }
        case .github:
            if case let .rows(items) = pullRequestSection(matching: query) { items.count } else { 1 }
        case .workflows:
            if case let .rows(items) = workflowSection(matching: query) { items.count } else { 1 }
        case .eas:
            if case let .rows(items) = buildSection(matching: query) { items.count } else { 1 }
        case .servers:
            if case let .rows(items) = serverSection(matching: query) { items.count } else { 1 }
        }
        return rows + (store.expansion.expanded == nil ? 0 : 4)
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
        case .server: nil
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

    /// Mensagem de cada conta com erro. Com 2+ contas no serviço, a mensagem leva o rótulo da conta.
    func failureMessages<Value: Sendable>(
        _ accounts: [AccountOutcome<Value>],
        service: AccountService,
        resource: String,
        tokenOwner: String
    ) -> [String] {
        accounts.compactMap { entry in
            guard let error = entry.outcome.error else { return nil }
            let text = SourceFailureMessage.text(resource: resource, tokenOwner: tokenOwner, error: error)
            guard let label = store.sharedAccountLabel(for: entry.account.id, service: service) else { return text }
            return "\(label): \(text)"
        }
    }

    /// Aviso de cada parte que falhou numa conta que carregou o resto. Mesmo prefixo de conta do `failureMessages`.
    func partialMessages<Value: Sendable>(
        _ accounts: [AccountOutcome<Value>],
        service: AccountService
    ) -> [String] {
        accounts.flatMap { entry in
            entry.partialErrors.map { partial in
                let text = SourceFailureMessage.partialText(scope: partial.scope, error: partial.error)
                guard let label = store.sharedAccountLabel(for: entry.account.id, service: service) else { return text }
                return "\(label): \(text)"
            }
        }
    }

    /// Busca case-insensitive nos campos da linha. Consulta vazia devolve tudo.
    static func section<Row: Equatable & Sendable>(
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

    private func deploymentRows(_ deployments: [Deployment]) -> [DeploymentRow] {
        StatusStore.latestPerProject(deployments)
            .sorted { $0.createdAt > $1.createdAt }
            .map { deployment in
                let state = DeploymentPresentation.label(for: deployment.state)
                let account = store.sharedAccountLabel(for: deployment.accountId, service: .vercel)
                return DeploymentRow(
                    id: deployment.id,
                    projectName: deployment.projectName,
                    branch: deployment.branch,
                    detail: [deployment.branch + " · " + state, account].compactMap(\.self).joined(separator: " · "),
                    symbolName: DeploymentPresentation.symbolName(for: deployment.state),
                    tone: DeploymentPresentation.tone(for: deployment.state),
                    timeLabel: RelativeTime.label(since: deployment.createdAt, now: now),
                    url: deployment.url
                )
            }
    }

    private func pullRequestRows(_ pullRequests: [PullRequest]) -> [PullRequestRow] {
        pullRequests.map { pullRequest in
            let role: String? = switch pullRequest.role {
            case .authored: "seu"
            case .reviewRequested: "revisão pedida"
            case .organization: nil
            }
            let account = store.sharedAccountLabel(for: pullRequest.accountId, service: .github)
            let parts = ["\(pullRequest.repository) #\(pullRequest.number)", role, account].compactMap(\.self)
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

import Foundation

/// Monta o popover a partir do snapshot do `StatusStore`. Não chama API: só lê o estado já buscado.
@MainActor
final class PopoverViewModel {
    let store: StatusStore
    let opener: any URLOpening
    let now: Date
    /// Filtro "Só alertas".
    let onlyAlerts: Bool

    init(store: StatusStore, opener: any URLOpening, now: Date, onlyAlerts: Bool = false) {
        self.onlyAlerts = onlyAlerts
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

    func badge(for tab: PopoverTab) -> TabBadge? {
        switch tab {
        case .vercel: TabBadge(deploymentRows(store.deployments).map(\.state))
        case .github, .workflows: TabBadge(pullRequestRows(store.pullRequests).map(\.state))
        case .eas: TabBadge(latestBuilds.map { RowState($0.state) })
        case .servers: TabBadge(store.servers.map { $0.isUp ? .ok : .failed })
        }
    }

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
            ).map(\.text).joined(separator: "\n"))
        }
        return Self.section(
            alerts(deploymentRows(store.deployments), \.state),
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
            ).map(\.text).joined(separator: "\n"))
        }
        return Self.section(
            alerts(pullRequestRows(store.pullRequests), \.state),
            query: query,
            fields: { [$0.title, $0.repository] }
        )
    }

    /// Avisos por conta com erro, quando outras contas do serviço trouxeram dados.
    /// Com todas com erro, a seção mostra o erro no lugar da lista.
    func accountWarnings(for tab: PopoverTab) -> [PopoverNotice] {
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

    /// Todas as contas da aba pararam só por limite de uso: o app se resolve sozinho.
    func isOnlyRateLimited(_ tab: PopoverTab) -> Bool {
        let errors: [any Error] = switch tab {
        case .vercel: store.deploymentAccounts.compactMap(\.outcome.error)
        case .github: store.pullRequestAccounts.compactMap(\.outcome.error)
        case .workflows: store.workflowAccounts.compactMap(\.outcome.error)
        case .eas: store.buildAccounts.compactMap(\.outcome.error)
        case .servers: []
        }
        return !errors.isEmpty && errors.allSatisfy { PopoverNotice("", error: $0).isTransient }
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
        let pinned = tab == .servers ? store.pinnedServers.count : 0
        return rows + pinned * 5 + (store.expansion.expanded == nil ? 0 : 4)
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
    ) -> [PopoverNotice] {
        accounts.compactMap { entry in
            guard let error = entry.outcome.error else { return nil }
            let shared = store.sharedAccountLabel(for: entry.account.id, service: service)
            let text: String
            switch error as? APIError {
            case .unauthorized?:
                return PopoverNotice(
                    "\(service.articleName) recusou o token da conta \(entry.account.label).",
                    error: error
                )
            case .rateLimited?:
                text = "Limite de uso \(tokenOwner) atingido. O app tenta de novo sozinho."
            default:
                text = SourceFailureMessage.text(resource: resource, tokenOwner: tokenOwner, error: error)
            }
            return PopoverNotice(shared.map { "\($0): \(text)" } ?? text, error: error)
        }
    }

    /// Aviso de cada parte que falhou numa conta que carregou o resto. Mesmo prefixo de conta do `failureMessages`.
    func partialMessages<Value: Sendable>(
        _ accounts: [AccountOutcome<Value>],
        service: AccountService
    ) -> [PopoverNotice] {
        accounts.flatMap { entry in
            entry.partialErrors.map { partial in
                let text = SourceFailureMessage.partialText(scope: partial.scope, error: partial.error)
                let shared = store.sharedAccountLabel(for: entry.account.id, service: service)
                return PopoverNotice(shared.map { "\($0): \(text)" } ?? text, error: partial.error)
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

    /// Com o filtro ligado, só o que pede atenção.
    func alerts<Row>(_ rows: [Row], _ state: (Row) -> RowState) -> [Row] {
        onlyAlerts ? rows.filter { state($0).needsAttention } : rows
    }

    private func deploymentRows(_ deployments: [Deployment]) -> [DeploymentRow] {
        StatusStore.latestPerProject(deployments)
            .sorted { (RowState($0.state), $1.createdAt) < (RowState($1.state), $0.createdAt) }
            .map { deployment in
                var state = DeploymentPresentation.label(for: deployment.state)
                var progress: Double?
                if RowState(deployment.state) == .running {
                    let elapsed = max(0, now.timeIntervalSince(deployment.buildingAt ?? deployment.createdAt))
                    state += " há \(DurationText.format(elapsed))"
                    progress = DeploymentTimeline.averageReadyDuration(
                        projectId: deployment.projectId,
                        in: store.deployments
                    ).map { min(elapsed / $0, 0.95) }
                }
                let account = store.sharedAccountLabel(for: deployment.accountId, service: .vercel)
                return DeploymentRow(
                    id: deployment.id,
                    projectName: deployment.projectName,
                    branch: deployment.branch,
                    detail: [deployment.branch + " · " + state, account].compactMap(\.self).joined(separator: " · "),
                    symbolName: DeploymentPresentation.symbolName(for: deployment.state),
                    tone: DeploymentPresentation.tone(for: deployment.state),
                    timeLabel: RowState(deployment.state) == .running
                        ? "" : RelativeTime.label(since: deployment.createdAt, now: now),
                    url: deployment.url,
                    state: RowState(deployment.state),
                    progress: progress
                )
            }
    }
}

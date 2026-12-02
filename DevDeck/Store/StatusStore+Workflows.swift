import Foundation

/// ETag e lista da última resposta de um repositório. 304 reaproveita `runs`.
struct WorkflowCacheEntry: Sendable {
    let etag: String?
    let runs: [WorkflowRun]
}

extension StatusStore {
    /// No máximo uma busca a cada 120 s (limite de taxa do GitHub); no máximo 4 repositórios em paralelo.
    nonisolated static let workflowRefreshInterval: TimeInterval = 120
    nonisolated static let workflowParallelism = 4

    /// Agregado das contas, no mesmo formato dos PRs.
    var workflowsOutcome: SourceOutcome<[WorkflowRun]> {
        Self.aggregate(workflowAccounts, merge: Self.uniqueWorkflowRuns)
    }

    /// Busca as execuções em andamento dos repositórios marcados. Só a aba Workflows aberta chama isto.
    /// Respeita o backoff compartilhado do GitHub e a janela de 120 s; `force` (Recarregar, Tentar de novo)
    /// ignora só a janela, nunca o backoff. Organizações marcadas não entram: o GitHub não lista execuções por org.
    func refreshWorkflows(force: Bool = false) async {
        guard !pullRequestsBackoff.isActive else { return }
        if !force, let last = lastWorkflowsFetchAt, Date().timeIntervalSince(last) < Self.workflowRefreshInterval {
            return
        }
        lastWorkflowsFetchAt = Date()

        let accounts = settings.accounts(for: .github)
        let (jobs, readFailures) = connectedAccounts(.github)
        let client = github
        let cache = workflowCache
        var results: [AccountOutcome<[WorkflowRun]>] = []
        var newCache: [String: WorkflowCacheEntry] = [:]
        for job in jobs {
            let (outcome, entries) = await Self.workflowRuns(for: job, client: client, cache: cache)
            results.append(outcome)
            newCache.merge(entries) { _, new in new }
        }
        results += readFailures.map { AccountOutcome(account: $0.account, outcome: .failed($0.error)) }

        workflowAccounts = Self.inAccountOrder(results, accounts)
        workflowRuns = Self.uniqueWorkflowRuns(Self.loaded(workflowAccounts))
        workflowCache = newCache
        pullRequestsBackoff.record(errors: workflowAccounts.flatMap {
            ($0.outcome.error.map { [$0] } ?? []) + $0.partialErrors.map(\.error)
        })
    }

    /// Mesma execução vista por duas contas conta uma vez; mais recentes primeiro.
    static func uniqueWorkflowRuns(_ runs: [WorkflowRun]) -> [WorkflowRun] {
        var seen = Set<Int>()
        return runs
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.startedAt > $1.startedAt }
    }

    nonisolated private static func cacheKey(_ job: AccountJob, _ repository: String) -> String {
        "\(job.account.id.uuidString)|\(repository)"
    }

    /// Cada repositório falha sozinho (aviso por repositório); a conta só falha se nenhum carregou.
    nonisolated private static func workflowRuns(
        for job: AccountJob,
        client: any GitHubClientProtocol,
        cache: [String: WorkflowCacheEntry]
    ) async -> (AccountOutcome<[WorkflowRun]>, [String: WorkflowCacheEntry]) {
        var runs: [WorkflowRun] = []
        var entries: [String: WorkflowCacheEntry] = [:]
        var partialErrors: [ScopedError] = []

        await withTaskGroup(of: (String, Result<WorkflowCacheEntry, any Error>).self) { group in
            var pending = job.selection.repositories.sorted().makeIterator()
            func addNext() {
                guard let repository = pending.next() else { return }
                let cached = cache[cacheKey(job, repository)]
                group.addTask {
                    await (repository, fetchEntry(repository, job: job, client: client, cached: cached))
                }
            }
            for _ in 0..<workflowParallelism { addNext() }
            for await (repository, result) in group {
                switch result {
                case let .success(entry):
                    runs += entry.runs
                    entries[cacheKey(job, repository)] = entry
                case let .failure(error):
                    partialErrors.append(ScopedError(scope: repository, error: error))
                }
                addNext()
            }
        }

        partialErrors.sort { $0.scope < $1.scope }
        if entries.isEmpty, let first = partialErrors.first {
            return (AccountOutcome(account: job.account, outcome: .failed(first.error)), entries)
        }
        return (AccountOutcome(account: job.account, outcome: .loaded(runs), partialErrors: partialErrors), entries)
    }

    nonisolated private static func fetchEntry(
        _ repository: String,
        job: AccountJob,
        client: any GitHubClientProtocol,
        cached: WorkflowCacheEntry?
    ) async -> Result<WorkflowCacheEntry, any Error> {
        do {
            switch try await client.fetchWorkflowRuns(repository: repository, token: job.token, etag: cached?.etag) {
            case .notModified:
                return .success(cached ?? WorkflowCacheEntry(etag: nil, runs: []))
            case let .runs(fetched, etag):
                let tagged = fetched.map { run -> WorkflowRun in
                    var copy = run
                    copy.accountId = job.account.id
                    return copy
                }
                return .success(WorkflowCacheEntry(etag: etag, runs: tagged))
            }
        } catch {
            return .failure(error)
        }
    }
}

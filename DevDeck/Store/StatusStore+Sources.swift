import Foundation

/// Busca de deploys e PRs por conta.
extension StatusStore {
    func loadDeployments() async -> [AccountOutcome<[Deployment]>] {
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

    func loadPullRequests() async -> [AccountOutcome<[PullRequest]>] {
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
        // Falha ao ler o CI não apaga a lista: a linha fica sem estado.
        let nodeIds = pullRequests.compactMap(\.nodeId)
        let states = (try? await client.fetchCIStates(nodeIds: nodeIds, token: job.token)) ?? [:]
        let tagged = pullRequests.map { pullRequest in
            var copy = pullRequest
            copy.accountId = job.account.id
            let status = pullRequest.nodeId.flatMap { states[$0] }
            copy.ci = status?.state
            copy.ciStartedAt = status?.startedAt
            copy.ciProgress = status?.progress
            return copy
        }
        return AccountOutcome(account: job.account, outcome: .loaded(tagged), partialErrors: partialErrors)
    }
}

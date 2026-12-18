import Foundation

/// Builds do EAS (aba EAS, US-08). Mesmo desenho dos deploys: conta com token, projetos marcados.
extension StatusStore {
    private static let buildsPerProject = 5

    func loadBuilds() async -> [AccountOutcome<[EASBuild]>] {
        let accounts = settings.accounts(for: .eas)
        let (jobs, readFailures) = connectedAccounts(.eas)
        let client = eas
        let limit = Self.buildsPerProject
        let fetched = await withTaskGroup(of: AccountOutcome<[EASBuild]>.self) { group in
            for job in jobs {
                group.addTask { await Self.builds(for: job, client: client, limit: limit) }
            }
            var results: [AccountOutcome<[EASBuild]>] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
        let failures = readFailures.map {
            AccountOutcome<[EASBuild]>(account: $0.account, outcome: .failed($0.error))
        }
        return Self.inAccountOrder(fetched + failures, accounts)
    }

    nonisolated private static func builds(
        for job: AccountJob,
        client: any EASClientProtocol,
        limit: Int
    ) async -> AccountOutcome<[EASBuild]> {
        let monitored = job.selection.projectIds
        guard !monitored.isEmpty else {
            return AccountOutcome(account: job.account, outcome: .loaded([]))
        }
        do {
            let projects = try await client.fetchProjects(token: job.token).filter { monitored.contains($0.id) }
            let builds = try await withThrowingTaskGroup(of: [EASBuild].self) { group in
                for project in projects {
                    group.addTask {
                        try await client.fetchBuilds(project: project, token: job.token, limit: limit)
                    }
                }
                var all: [EASBuild] = []
                for try await batch in group {
                    all += batch
                }
                return all
            }
            return AccountOutcome(account: job.account, outcome: .loaded(builds))
        } catch {
            return AccountOutcome(account: job.account, outcome: .failed(error))
        }
    }

    /// Mesmo build visto por duas contas conta uma vez; mais novo primeiro.
    static func uniqueBuilds(_ builds: [EASBuild]) -> [EASBuild] {
        var seen = Set<String>()
        return builds
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Build mais recente de cada projeto, perfil e plataforma. Define o vermelho do ícone.
    static func latestPerTarget(_ builds: [EASBuild]) -> [EASBuild] {
        Dictionary(grouping: builds) { [$0.project.id, $0.profile ?? "", $0.platform] }
            .values
            .compactMap { $0.max { $0.createdAt < $1.createdAt } }
    }
}

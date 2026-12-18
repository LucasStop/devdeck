import Foundation

extension StatusStore {
    /// Vermelho se o deploy mais recente de algum projeto falhou, em qualquer conta (mesmo com erro de outra fonte);
    /// cinza se alguma fonte configurada falhou ou se não há deploy; verde caso contrário.
    static func aggregate(
        loadedDeployments: [Deployment],
        deploymentsFailed: Bool,
        pullRequestsFailed: Bool,
        loadedBuilds: [EASBuild] = [],
        buildsFailed: Bool = false,
        serverHealth: [HTTPHealth] = []
    ) -> MenuBarStatus {
        let latest = latestPerProject(loadedDeployments)
        let latestBuilds = latestPerTarget(loadedBuilds)
        let failedSomething = latest.contains { $0.state == .error } || latestBuilds.contains { $0.state == .errored }
        if failedSomething || serverHealth.contains(where: { !$0.isUp }) {
            return .failed
        }
        if deploymentsFailed || pullRequestsFailed || buildsFailed { return .noData }
        return latest.isEmpty && latestBuilds.isEmpty && serverHealth.isEmpty ? .noData : .ok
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

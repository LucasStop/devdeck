import Foundation
import Observation

/// Linha do popover que está expandida. Só uma por vez, em qualquer aba.
enum LineKey: Hashable, Sendable {
    case deployment(id: String)
    case pullRequest(id: Int)
}

/// Detalhe da linha expandida (D06). Só a linha aberta faz chamada extra; o refresh do `StatusStore` a recarrega.
@MainActor
@Observable
final class ExpandedLineStore {
    private(set) var expanded: LineKey?
    /// Etapas finas do build. nil = não lidas ou marcador não reconhecido: vale só a etapa base.
    private(set) var buildStages: [BuildStage]?
    /// nil = carregando.
    private(set) var checks: SourceOutcome<[CheckRun]>?

    private var headSha: String?
    /// Deploy com erro já lido nesta expansão: erro não muda, então não relê a cada refresh.
    private var eventsReadFor: String?

    private let keychain: any KeychainStore
    private let vercel: any VercelClientProtocol
    private let github: any GitHubClientProtocol
    private let settings: SettingsStore

    init(
        keychain: any KeychainStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        settings: SettingsStore
    ) {
        self.keychain = keychain
        self.vercel = vercel
        self.github = github
        self.settings = settings
    }

    /// Expande a linha, ou recolhe se já estava aberta. Abrir outra linha recolhe a atual.
    func toggle(_ key: LineKey, deployments: [Deployment], pullRequests: [PullRequest]) async {
        if expanded == key {
            collapse()
            return
        }
        expanded = key
        buildStages = nil
        checks = nil
        headSha = nil
        eventsReadFor = nil
        await load(deployments: deployments, pullRequests: pullRequests)
    }

    /// Chamado a cada ciclo do `StatusStore`. Sem linha expandida, não faz nada.
    func refresh(deployments: [Deployment], pullRequests: [PullRequest]) async {
        await load(deployments: deployments, pullRequests: pullRequests)
    }

    private func collapse() {
        expanded = nil
        buildStages = nil
        checks = nil
        headSha = nil
        eventsReadFor = nil
    }

    private func load(deployments: [Deployment], pullRequests: [PullRequest]) async {
        switch expanded {
        case let .deployment(id)?:
            guard let deployment = deployments.first(where: { $0.id == id }) else { return }
            await loadBuildStages(deployment)
        case let .pullRequest(id)?:
            guard let pullRequest = pullRequests.first(where: { $0.id == id }) else { return }
            await loadChecks(pullRequest)
        case nil:
            return
        }
    }

    /// Lê o log só com deploy em andamento, ou uma vez quando falhou. Falha de leitura cai na etapa base, sem erro.
    private func loadBuildStages(_ deployment: Deployment) async {
        let inProgress = [DeploymentState.queued, .building, .initializing].contains(deployment.state)
        let readsFailure = deployment.state == .error && eventsReadFor != deployment.id
        guard inProgress || readsFailure else { return }
        eventsReadFor = deployment.id

        guard let token = try? keychain.read(for: .vercel) else { return }
        let events = try? await vercel.fetchBuildEvents(
            deploymentId: deployment.id,
            token: token,
            teamId: settings.vercelTeamId
        )
        guard expanded == .deployment(id: deployment.id) else { return }
        buildStages = events.flatMap(BuildLogParser.stages(from:))
    }

    private func loadChecks(_ pullRequest: PullRequest) async {
        let key = LineKey.pullRequest(id: pullRequest.id)
        guard let token = try? keychain.read(for: .github) else {
            checks = .notConfigured
            return
        }
        do {
            if headSha == nil {
                headSha = try await github.fetchHeadSha(
                    repository: pullRequest.repository,
                    number: pullRequest.number,
                    token: token
                )
            }
            guard expanded == key, let headSha else { return }
            let runs = try await github.fetchCheckRuns(
                repository: pullRequest.repository,
                sha: headSha,
                token: token
            )
            guard expanded == key else { return }
            checks = .loaded(runs)
        } catch {
            guard expanded == key else { return }
            checks = .failed(error)
        }
    }
}

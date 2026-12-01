import Foundation
import Observation

/// Ajustes (D04). Edita rascunhos e só grava no `Save`. Tokens vão para o Keychain e nunca voltam para a tela.
/// Tudo começa desmarcado: fonte sem nada marcado não aparece no popover.
@MainActor
@Observable
final class SettingsViewModel {
    static let intervalRange = 15...3_600
    static let intervalStep = 15

    var vercelDraft = ""
    var githubDraft = ""
    var intervalSeconds = SettingsStore.defaultRefreshIntervalSeconds
    var launchAtLogin = false
    var notifyOnFailure = true
    /// nil = conta pessoal.
    var teamDraft: String?
    var projectSearch = ""
    var repositorySearch = ""

    private(set) var monitoredProjectDraft: Set<String> = []
    private(set) var monitoredRepositoryDraft: Set<String> = []
    private(set) var monitoredOrganizationDraft: Set<String> = []
    private(set) var organizations: [GitHubOrganization] = []
    private(set) var organizationsMessage: String?
    private(set) var isLoadingOrganizations = false
    private(set) var teams: [VercelTeam] = []
    private(set) var teamsMessage: String?
    private(set) var projects: [VercelProject] = []
    private(set) var projectsMessage: String?
    private(set) var isLoadingProjects = false
    private(set) var repositories: [GitHubRepository] = []
    private(set) var repositoriesMessage: String?
    private(set) var isLoadingRepositories = false
    private(set) var savedTokens: Set<KeychainAccount> = []
    private(set) var errorMessage: String?

    private let keychain: any KeychainStore
    private let settings: SettingsStore
    private let vercel: any VercelClientProtocol
    private let github: any GitHubClientProtocol
    private let onSaved: @MainActor () -> Void

    init(
        keychain: any KeychainStore,
        settings: SettingsStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        onSaved: @escaping @MainActor () -> Void
    ) {
        self.keychain = keychain
        self.settings = settings
        self.vercel = vercel
        self.github = github
        self.onSaved = onSaved
        resetDrafts()
        refreshSavedTokens()
    }

    /// Ao abrir a tela: descarta rascunhos não salvos e carrega times, projetos e repositórios.
    func reload() async {
        resetDrafts()
        refreshSavedTokens()
        await loadTeams()
        await loadProjects()
        await loadRepositories()
        await loadOrganizations()
    }

    func isProjectMonitored(_ id: String) -> Bool {
        monitoredProjectDraft.contains(id)
    }

    func isRepositoryMonitored(_ fullName: String) -> Bool {
        monitoredRepositoryDraft.contains(fullName)
    }

    func isOrganizationMonitored(_ login: String) -> Bool {
        monitoredOrganizationDraft.contains(login)
    }

    func toggleProject(_ id: String) {
        monitoredProjectDraft = Self.toggled(monitoredProjectDraft, id)
    }

    func toggleRepository(_ fullName: String) {
        monitoredRepositoryDraft = Self.toggled(monitoredRepositoryDraft, fullName)
    }

    func toggleOrganization(_ login: String) {
        monitoredOrganizationDraft = Self.toggled(monitoredOrganizationDraft, login)
    }

    /// "N de M marcadas": conta só o que está carregado na lista.
    var checkedOrganizationCount: Int {
        organizations.filter { isOrganizationMonitored($0.login) }.count
    }

    /// Marca ou desmarca de uma vez o que a busca está mostrando.
    func setFilteredProjects(checked: Bool) {
        let ids = Set(filteredProjects.map(\.id))
        monitoredProjectDraft = checked ? monitoredProjectDraft.union(ids) : monitoredProjectDraft.subtracting(ids)
    }

    func setFilteredRepositories(checked: Bool) {
        let names = Set(filteredRepositories.map(\.fullName))
        monitoredRepositoryDraft = checked
            ? monitoredRepositoryDraft.union(names) : monitoredRepositoryDraft.subtracting(names)
    }

    /// "N de M marcados": conta só o que está carregado na lista.
    var checkedProjectCount: Int {
        projects.filter { isProjectMonitored($0.id) }.count
    }

    var checkedRepositoryCount: Int {
        repositories.filter { isRepositoryMonitored($0.fullName) }.count
    }

    /// Filtro da busca de Ajustes: case-insensitive, sobre o nome do projeto ou do repositório.
    var filteredProjects: [VercelProject] {
        Self.filter(projects, query: projectSearch, name: \.name)
    }

    var filteredRepositories: [GitHubRepository] {
        Self.filter(repositories, query: repositorySearch, name: \.fullName)
    }

    func save() async {
        errorMessage = nil
        let vercelChanged = !vercelDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let githubChanged = !githubDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        do {
            for (account, draft) in [(KeychainAccount.vercel, vercelDraft), (.github, githubDraft)]
            where !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try keychain.save(draft, for: account)
            }
        } catch {
            errorMessage = "Não deu para salvar o token no Keychain. Tente de novo."
            refreshSavedTokens()
            return
        }
        vercelDraft = ""
        githubDraft = ""
        refreshSavedTokens()

        settings.vercelTeamId = teamDraft
        settings.monitoredProjectIds = monitoredProjectDraft
        settings.monitoredRepositories = monitoredRepositoryDraft
        settings.monitoredOrganizations = monitoredOrganizationDraft
        settings.refreshIntervalSeconds = intervalSeconds
        settings.notifyOnFailure = notifyOnFailure
        if launchAtLogin != settings.launchAtLogin {
            do {
                try settings.setLaunchAtLogin(launchAtLogin)
            } catch {
                errorMessage = "Não deu para mudar a abertura no login. Tente de novo."
                launchAtLogin = settings.launchAtLogin
            }
        }

        if vercelChanged {
            await loadTeams()
            await loadProjects()
        }
        if githubChanged {
            await loadRepositories()
            await loadOrganizations()
        }
        onSaved()
    }

    /// Chamado ao trocar o time no seletor: recarrega a lista de projetos do time escolhido no rascunho.
    func loadProjects() async {
        projectsMessage = nil
        guard let token = try? keychain.read(for: .vercel) else {
            projects = []
            projectsMessage = "Salve o token da Vercel para escolher os projetos."
            return
        }
        isLoadingProjects = true
        defer { isLoadingProjects = false }
        do {
            projects = try await vercel.fetchProjects(token: token, teamId: teamDraft)
        } catch {
            projects = []
            projectsMessage = SourceFailureMessage.text(resource: "os projetos", tokenOwner: "da Vercel", error: error)
        }
    }

    private func loadTeams() async {
        teamsMessage = nil
        guard let token = try? keychain.read(for: .vercel) else {
            teams = []
            return
        }
        do {
            teams = try await vercel.fetchTeams(token: token)
        } catch {
            teams = []
            teamsMessage = SourceFailureMessage.text(resource: "os times", tokenOwner: "da Vercel", error: error)
        }
    }

    /// Erro de listagem fica na seção de organizações; não derruba a aba nem a lista de repositórios.
    private func loadOrganizations() async {
        organizationsMessage = nil
        guard let token = try? keychain.read(for: .github) else {
            organizations = []
            organizationsMessage = "Salve o token do GitHub para escolher as organizações."
            return
        }
        isLoadingOrganizations = true
        defer { isLoadingOrganizations = false }
        do {
            organizations = try await github.fetchOrganizations(token: token)
        } catch {
            organizations = []
            organizationsMessage = SourceFailureMessage.text(
                resource: "as organizações",
                tokenOwner: "do GitHub",
                error: error
            )
        }
    }

    private func loadRepositories() async {
        repositoriesMessage = nil
        guard let token = try? keychain.read(for: .github) else {
            repositories = []
            repositoriesMessage = "Salve o token do GitHub para escolher os repositórios."
            return
        }
        isLoadingRepositories = true
        defer { isLoadingRepositories = false }
        do {
            repositories = try await github.fetchRepositories(token: token)
        } catch {
            repositories = []
            repositoriesMessage = SourceFailureMessage.text(
                resource: "os repositórios",
                tokenOwner: "do GitHub",
                error: error
            )
        }
    }

    private func resetDrafts() {
        vercelDraft = ""
        githubDraft = ""
        intervalSeconds = settings.refreshIntervalSeconds
        launchAtLogin = settings.launchAtLogin
        notifyOnFailure = settings.notifyOnFailure
        teamDraft = settings.vercelTeamId
        monitoredProjectDraft = settings.monitoredProjectIds
        monitoredRepositoryDraft = settings.monitoredRepositories
        monitoredOrganizationDraft = settings.monitoredOrganizations
        projectSearch = ""
        repositorySearch = ""
        errorMessage = nil
    }

    private func refreshSavedTokens() {
        savedTokens = Set(KeychainAccount.allCases.filter { (try? keychain.read(for: $0)) != nil })
    }

    private static func toggled(_ selection: Set<String>, _ id: String) -> Set<String> {
        var updated = selection
        if updated.contains(id) {
            updated.remove(id)
        } else {
            updated.insert(id)
        }
        return updated
    }

    private static func filter<Item>(_ items: [Item], query: String, name: KeyPath<Item, String>) -> [Item] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return items }
        return items.filter { $0[keyPath: name].localizedCaseInsensitiveContains(term) }
    }
}

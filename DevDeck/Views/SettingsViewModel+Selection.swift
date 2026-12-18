import Foundation

/// Seleção da conta do painel (projetos, repositórios, organizações, time) e a busca de Ajustes.
/// Separado de `SettingsViewModel` para manter o tipo abaixo do limite do SwiftLint.
extension SettingsViewModel {
    // MARK: - Seleção da conta do painel

    func isProjectMonitored(_ id: String) -> Bool {
        selection(for: .vercel).projectIds.contains(id)
    }

    func isRepositoryMonitored(_ fullName: String) -> Bool {
        selection(for: .github).repositories.contains(fullName)
    }

    func isOrganizationMonitored(_ login: String) -> Bool {
        selection(for: .github).organizations.contains(login)
    }

    func toggleProject(_ id: String) {
        updateSelection(for: .vercel) { $0.projectIds = Self.toggled($0.projectIds, id) }
    }

    func isBuildProjectMonitored(_ id: String) -> Bool {
        selection(for: .eas).projectIds.contains(id)
    }

    func toggleBuildProject(_ id: String) {
        updateSelection(for: .eas) { $0.projectIds = Self.toggled($0.projectIds, id) }
    }

    var checkedBuildProjectCount: Int {
        easProjects.filter { isBuildProjectMonitored($0.id) }.count
    }

    func toggleRepository(_ fullName: String) {
        updateSelection(for: .github) { $0.repositories = Self.toggled($0.repositories, fullName) }
    }

    func toggleOrganization(_ login: String) {
        updateSelection(for: .github) { $0.organizations = Self.toggled($0.organizations, login) }
    }

    /// Time da conta Vercel do painel. nil = conta pessoal.
    var teamDraft: String? {
        get { selection(for: .vercel).teamId }
        set { updateSelection(for: .vercel) { $0.teamId = newValue } }
    }

    /// "N de M marcadas": conta só o que está carregado na lista.
    var checkedOrganizationCount: Int {
        organizations.filter { isOrganizationMonitored($0.login) }.count
    }

    /// Marca ou desmarca de uma vez o que a busca está mostrando.
    func setFilteredProjects(checked: Bool) {
        let ids = Set(filteredProjects.map(\.id))
        updateSelection(for: .vercel) {
            $0.projectIds = checked ? $0.projectIds.union(ids) : $0.projectIds.subtracting(ids)
        }
    }

    func setFilteredRepositories(checked: Bool) {
        let names = Set(filteredRepositories.map(\.fullName))
        updateSelection(for: .github) {
            $0.repositories = checked ? $0.repositories.union(names) : $0.repositories.subtracting(names)
        }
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

    func selection(for service: AccountService) -> AccountSelection {
        guard let id = selectedAccount(for: service)?.id else { return AccountSelection() }
        return selectionDrafts[id] ?? AccountSelection()
    }

    func updateSelection(for service: AccountService, _ change: (inout AccountSelection) -> Void) {
        guard let id = selectedAccount(for: service)?.id else { return }
        var selection = selectionDrafts[id] ?? AccountSelection()
        change(&selection)
        selectionDrafts[id] = selection
    }

    static func toggled(_ selection: Set<String>, _ id: String) -> Set<String> {
        var updated = selection
        if updated.contains(id) {
            updated.remove(id)
        } else {
            updated.insert(id)
        }
        return updated
    }

    static func filter<Item>(_ items: [Item], query: String, name: KeyPath<Item, String>) -> [Item] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return items }
        return items.filter { $0[keyPath: name].localizedCaseInsensitiveContains(term) }
    }
}

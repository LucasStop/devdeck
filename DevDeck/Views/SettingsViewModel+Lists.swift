import Foundation

/// Carregamento das listas da Vercel e do GitHub (times, projetos, organizações, repositórios) da conta selecionada.
/// Separado de `SettingsViewModel` para manter o tipo abaixo do limite do SwiftLint.
extension SettingsViewModel {
    // MARK: - Listas

    /// Chamado ao trocar o time no seletor, e ao salvar: recarrega os projetos da conta do painel.
    func loadProjects() async {
        projectsMessage = nil
        guard let account = selectedAccount(for: .vercel) else {
            projects = []
            projectsMessage = "Adicione uma conta da Vercel para escolher os projetos."
            return
        }
        guard let token = readToken(for: account) else {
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
        guard let account = selectedAccount(for: .vercel), let token = readToken(for: account) else {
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
        guard let account = selectedAccount(for: .github) else {
            organizations = []
            organizationsMessage = "Adicione uma conta do GitHub para escolher as organizações."
            return
        }
        guard let token = readToken(for: account) else {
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
        guard let account = selectedAccount(for: .github) else {
            repositories = []
            repositoriesMessage = "Adicione uma conta do GitHub para escolher os repositórios."
            return
        }
        guard let token = readToken(for: account) else {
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

    private func loadEASProjects() async {
        easProjectsMessage = nil
        guard let account = selectedAccount(for: .eas) else {
            easProjects = []
            easProjectsMessage = "Adicione uma conta da Expo para escolher os projetos."
            return
        }
        guard let token = readToken(for: account) else {
            easProjects = []
            easProjectsMessage = "Salve o token da Expo para escolher os projetos."
            return
        }
        isLoadingEASProjects = true
        defer { isLoadingEASProjects = false }
        do {
            easProjects = try await eas.fetchProjects(token: token)
        } catch {
            easProjects = []
            easProjectsMessage = SourceFailureMessage.text(resource: "os projetos", tokenOwner: "da Expo", error: error)
        }
    }

    func loadLists(for service: AccountService) async {
        switch service {
        case .github:
            await loadRepositories()
            await loadOrganizations()
        case .vercel:
            await loadTeams()
            await loadProjects()
        case .eas:
            await loadEASProjects()
        }
    }
}

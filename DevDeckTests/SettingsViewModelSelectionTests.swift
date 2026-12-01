@testable import DevDeck
import Foundation
import Testing

/// Seleção da conta do painel, listas, busca e contagens dos Ajustes (D07).
@MainActor
@Suite("SettingsViewModel: seleção e listas")
struct SettingsViewModelSelectionTests {
    @Test("Sem token da Vercel, a lista de projetos pede o token em vez de chamar a API")
    func withoutVercelTokenAsksForIt() async {
        let harness = SettingsHarness.make(tokens: [:])

        await harness.model.reload()

        #expect(harness.model.projects.isEmpty)
        #expect(harness.model.projectsMessage == "Salve o token da Vercel para escolher os projetos.")
    }

    @Test("Sem token do GitHub, a lista de repositórios pede o token")
    func withoutGitHubTokenAsksForIt() async {
        let harness = SettingsHarness.make(tokens: [:])

        await harness.model.reload()

        #expect(harness.model.repositories.isEmpty)
        #expect(harness.model.repositoriesMessage == "Salve o token do GitHub para escolher os repositórios.")
    }

    @Test("Lista de projetos carrega da Vercel da conta selecionada")
    func reloadLoadsProjects() async {
        let harness = SettingsHarness.make()

        await harness.model.reload()

        #expect(harness.model.projects.map(\.id) == ["prj_site", "prj_api"])
        #expect(harness.model.projectsMessage == nil)
        #expect(harness.model.teams.map(\.id) == ["team_x"])
    }

    @Test("Tudo desmarcado por padrão: nenhum projeto nem repositório vem marcado")
    func nothingCheckedByDefault() async {
        let harness = SettingsHarness.make()

        await harness.model.reload()

        #expect(harness.model.checkedProjectCount == 0)
        #expect(harness.model.checkedRepositoryCount == 0)
        #expect(harness.model.projects.count == 2)
        #expect(harness.model.repositories.count == 2)
    }

    @Test("Marcar e desmarcar projeto só mexe na seleção da conta")
    func togglingProjectOnlyChangesSelection() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()

        harness.model.toggleProject("prj_api")
        #expect(harness.model.isProjectMonitored("prj_api"))
        #expect(harness.model.checkedProjectCount == 1)

        harness.model.toggleProject("prj_api")
        #expect(harness.model.isProjectMonitored("prj_api") == false)
        #expect(harness.model.checkedProjectCount == 0)
    }

    @Test("Dá para desmarcar o último projeto e salvar com nada marcado")
    func canUncheckLastProject() async {
        let harness = SettingsHarness.make(monitored: ["prj_site"])
        await harness.model.reload()

        harness.model.toggleProject("prj_site")
        await harness.model.save()

        #expect(harness.settings.selection(for: TestAccounts.vercel.id).projectIds.isEmpty)
    }

    @Test("Seleção salva volta ao reabrir a tela; rascunho de projeto não salvo é descartado")
    func reopeningDiscardsUnsavedSelection() async {
        let harness = SettingsHarness.make(monitored: ["prj_site"])
        await harness.model.reload()
        harness.model.toggleProject("prj_api")

        await harness.model.reload()

        #expect(harness.model.isProjectMonitored("prj_site"))
        #expect(harness.model.isProjectMonitored("prj_api") == false)
    }

    @Test("Escolher o time salva o teamId da conta e volta ao reabrir a tela")
    func teamChoicePersists() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()
        #expect(harness.model.teamDraft == nil)

        harness.model.teamDraft = "team_x"
        await harness.model.save()

        #expect(harness.settings.selection(for: TestAccounts.vercel.id).teamId == "team_x")
        await harness.model.reload()
        #expect(harness.model.teamDraft == "team_x")
    }

    @Test("Busca de Ajustes filtra projetos e repositórios sem diferenciar maiúscula")
    func settingsSearchFiltersEachList() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()

        harness.model.projectSearch = "API"
        harness.model.repositorySearch = "painel"

        #expect(harness.model.filteredProjects.map(\.name) == ["api-pucpr"])
        #expect(harness.model.filteredRepositories.map(\.fullName) == ["LucasStop/ong-painel"])
    }

    @Test("Marcar e desmarcar todos atua só sobre o resultado da busca")
    func bulkToggleRespectsSearch() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()

        harness.model.projectSearch = "API"
        harness.model.setFilteredProjects(checked: true)
        #expect(harness.model.checkedProjectCount == 1)
        #expect(harness.model.isProjectMonitored(harness.model.filteredProjects[0].id))

        harness.model.projectSearch = ""
        harness.model.setFilteredProjects(checked: true)
        #expect(harness.model.checkedProjectCount == harness.model.projects.count)
        harness.model.setFilteredProjects(checked: false)
        #expect(harness.model.checkedProjectCount == 0)

        harness.model.setFilteredRepositories(checked: true)
        #expect(harness.model.checkedRepositoryCount == harness.model.repositories.count)
    }

    @Test("Contagem de repositórios marcados conta só o que está carregado")
    func checkedRepositoryCountUsesLoadedList() async {
        let harness = SettingsHarness.make(repositories: ["LucasStop/devdeck", "LucasStop/removido"])
        await harness.model.reload()

        #expect(harness.model.checkedRepositoryCount == 1)
        #expect(harness.model.repositories.count == 2)
    }

    @Test("Organizações carregam desmarcadas; marcar, desmarcar e salvar persiste")
    func organizationSelectionPersists() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()
        #expect(harness.model.organizations.map(\.login) == ["oparceiro", "pucpr-labs", "adote-um-vira-lata"])
        #expect(harness.model.checkedOrganizationCount == 0)

        harness.model.toggleOrganization("oparceiro")
        #expect(harness.model.checkedOrganizationCount == 1)
        await harness.model.save()

        #expect(harness.settings.selection(for: TestAccounts.github.id).organizations == ["oparceiro"])
        await harness.model.reload()
        #expect(harness.model.isOrganizationMonitored("oparceiro"))
    }

    @Test("Erro ao listar organizações vira mensagem na seção e não derruba repositórios")
    func organizationListingErrorStaysInItsSection() async {
        let harness = SettingsHarness.make(
            github: SettingsHarness.makeGitHub(organizationsError: APIError.forbidden)
        )

        await harness.model.reload()

        #expect(harness.model.organizations.isEmpty)
        #expect(harness.model.organizationsMessage != nil)
        #expect(harness.model.repositoriesMessage == nil)
        #expect(harness.model.repositories.count == 2)
    }

    @Test("Seleção é isolada por conta: trocar de conta mostra as listas dela e a marcação não vaza")
    func selectionIsIsolatedPerAccount() async throws {
        let workKey = KeychainAccount.token(for: TestAccounts.workGitHub)
        var tokens = SettingsHarness.defaultTokens
        tokens[workKey] = "work-token"
        var github = SettingsHarness.makeGitHub()
        github.repositoriesByToken["work-token"] = [GitHubRepository(id: 9, fullName: "empresa-x/api")]
        let harness = SettingsHarness.make(
            tokens: tokens,
            accounts: [TestAccounts.github, TestAccounts.workGitHub],
            github: github
        )
        await harness.model.reload()

        await harness.model.selectAccount(TestAccounts.workGitHub.id)
        #expect(harness.model.repositories.map(\.fullName) == ["empresa-x/api"])
        harness.model.toggleRepository("empresa-x/api")
        await harness.model.save()

        #expect(harness.settings.selection(for: TestAccounts.workGitHub.id).repositories == ["empresa-x/api"])
        #expect(harness.settings.selection(for: TestAccounts.github.id).repositories.isEmpty)
    }
}

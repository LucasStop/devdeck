@testable import DevDeck
import Foundation
import Testing

@MainActor
@Suite("SettingsViewModel")
struct SettingsViewModelTests {
    private static let vercelProjects = [
        VercelProject(id: "prj_site", name: "site-pucpr"),
        VercelProject(id: "prj_api", name: "api-pucpr")
    ]

    private static let repositories = [
        GitHubRepository(id: 1, fullName: "LucasStop/devdeck"),
        GitHubRepository(id: 2, fullName: "LucasStop/ong-painel")
    ]

    private static let organizations = [
        GitHubOrganization(id: 10, login: "oparceiro"),
        GitHubOrganization(id: 11, login: "pucpr-labs"),
        GitHubOrganization(id: 12, login: "adote-um-vira-lata")
    ]

    private struct Harness {
        let model: SettingsViewModel
        let keychain: FakeKeychainStore
        let settings: SettingsStore
        let preferences: MemoryPreferences
        let loginItem: FakeLoginItem
        let saves: SaveCounter
    }

    @MainActor
    final class SaveCounter {
        var count = 0
    }

    private static func makeHarness(
        tokens: [KeychainAccount: String] = [.vercel: "vercel-secret-token"],
        monitored: Set<String> = [],
        repositories monitoredRepositories: Set<String> = [],
        organizationsError: (any Error)? = nil
    ) -> Harness {
        let keychain = FakeKeychainStore(tokens)
        let preferences = MemoryPreferences()
        let loginItem = FakeLoginItem()
        let settings = makeSettings(
            monitored: monitored,
            repositories: monitoredRepositories,
            preferences: preferences,
            loginItem: loginItem
        )
        let saves = SaveCounter()
        let model = SettingsViewModel(
            keychain: keychain,
            settings: settings,
            vercel: FakeVercelClient(
                teams: [VercelTeam(id: "team_x", name: "Time da empresa")],
                projects: vercelProjects
            ),
            github: FakeGitHubClient(
                repositories: repositories,
                organizations: organizations,
                organizationsError: organizationsError
            ),
            onSaved: { saves.count += 1 }
        )
        return Harness(
            model: model,
            keychain: keychain,
            settings: settings,
            preferences: preferences,
            loginItem: loginItem,
            saves: saves
        )
    }

    @Test("Token vai só para o Keychain: não aparece nas preferências e o campo volta vazio")
    func tokenStaysOutOfPreferences() async throws {
        let harness = Self.makeHarness(tokens: [:])
        harness.model.vercelDraft = "vercel-secret-token"
        harness.model.githubDraft = "github-secret-token"

        await harness.model.save()

        #expect(try harness.keychain.read(for: .vercel) == "vercel-secret-token")
        #expect(try harness.keychain.read(for: .github) == "github-secret-token")
        let stored = harness.preferences.values.values.map { String(describing: $0) }
        #expect(stored.allSatisfy { !$0.contains("secret-token") })
        #expect(harness.model.vercelDraft.isEmpty)
        #expect(harness.model.githubDraft.isEmpty)
        #expect(harness.model.savedTokens == [.vercel, .github])
    }

    @Test("Campo de token vazio não apaga o token já salvo")
    func emptyDraftKeepsSavedToken() async throws {
        let harness = Self.makeHarness()

        await harness.model.save()

        #expect(try harness.keychain.read(for: .vercel) == "vercel-secret-token")
        #expect(harness.model.savedTokens == [.vercel])
    }

    @Test("Salvar grava preferências, avisa a tela e reinicia o polling pelo callback")
    func savePersistsAndNotifies() async {
        let harness = Self.makeHarness()
        harness.model.intervalSeconds = 120
        harness.model.notifyOnFailure = false
        harness.model.launchAtLogin = true

        await harness.model.save()

        #expect(harness.settings.refreshIntervalSeconds == 120)
        #expect(harness.settings.notifyOnFailure == false)
        #expect(harness.settings.launchAtLogin)
        #expect(harness.loginItem.requests == [true])
        #expect(harness.saves.count == 1)
    }

    @Test("Lista de projetos carrega da Vercel depois de salvar o token")
    func reloadLoadsProjects() async {
        let harness = Self.makeHarness()

        await harness.model.reload()

        #expect(harness.model.projects.map(\.id) == ["prj_site", "prj_api"])
        #expect(harness.model.projectsMessage == nil)
    }

    @Test("Sem token da Vercel, a lista pede o token em vez de chamar a API")
    func withoutVercelTokenAsksForIt() async {
        let harness = Self.makeHarness(tokens: [:])

        await harness.model.reload()

        #expect(harness.model.projects.isEmpty)
        #expect(harness.model.projectsMessage == "Salve o token da Vercel para escolher os projetos.")
    }

    @Test("Tudo desmarcado por padrão: nenhum projeto nem repositório vem marcado")
    func nothingCheckedByDefault() async {
        let harness = Self.makeHarness(tokens: [.vercel: "v", .github: "g"])

        await harness.model.reload()

        #expect(harness.model.monitoredProjectDraft.isEmpty)
        #expect(harness.model.monitoredRepositoryDraft.isEmpty)
        #expect(harness.model.checkedProjectCount == 0)
        #expect(harness.model.checkedRepositoryCount == 0)
        #expect(harness.model.projects.count == 2)
        #expect(harness.model.repositories.count == 2)
    }

    @Test("Marcar e desmarcar projeto só mexe na seleção")
    func togglingProjectOnlyChangesSelection() async {
        let harness = Self.makeHarness()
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
        let harness = Self.makeHarness(monitored: ["prj_site"])
        await harness.model.reload()

        harness.model.toggleProject("prj_site")
        await harness.model.save()

        #expect(harness.settings.monitoredProjectIds.isEmpty)
    }

    @Test("Seleção salva é restaurada ao reabrir a tela; rascunho não salvo é descartado")
    func reopeningDiscardsUnsavedDrafts() async {
        let harness = Self.makeHarness(monitored: ["prj_site"])
        await harness.model.reload()
        harness.model.intervalSeconds = 300
        harness.model.toggleProject("prj_api")

        await harness.model.reload()

        #expect(harness.model.monitoredProjectDraft == ["prj_site"])
        #expect(harness.model.intervalSeconds == 60)
    }

    @Test("Escolher o time salva o teamId e volta ao reabrir a tela")
    func teamChoicePersists() async {
        let harness = Self.makeHarness()
        await harness.model.reload()
        #expect(harness.model.teams.map(\.id) == ["team_x"])
        #expect(harness.model.teamDraft == nil)

        harness.model.teamDraft = "team_x"
        await harness.model.save()

        #expect(harness.settings.vercelTeamId == "team_x")
        await harness.model.reload()
        #expect(harness.model.teamDraft == "team_x")
    }

    @Test("Busca de Ajustes filtra projetos e repositórios sem diferenciar maiúscula")
    func settingsSearchFiltersEachList() async {
        let harness = Self.makeHarness(tokens: [.vercel: "v", .github: "g"])
        await harness.model.reload()

        harness.model.projectSearch = "API"
        harness.model.repositorySearch = "painel"

        #expect(harness.model.filteredProjects.map(\.name) == ["api-pucpr"])
        #expect(harness.model.filteredRepositories.map(\.fullName) == ["LucasStop/ong-painel"])
    }

    @Test("Marcar e desmarcar todos atua só sobre o resultado da busca")
    func bulkToggleRespectsSearch() async {
        let harness = Self.makeHarness(tokens: [.vercel: "v", .github: "g"])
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
        let harness = Self.makeHarness(
            tokens: [.vercel: "v", .github: "g"],
            repositories: ["LucasStop/devdeck", "LucasStop/removido"]
        )
        await harness.model.reload()

        #expect(harness.model.checkedRepositoryCount == 1)
        #expect(harness.model.repositories.count == 2)
    }

    @Test("Sem token do GitHub, a lista de repositórios pede o token")
    func withoutGitHubTokenAsksForIt() async {
        let harness = Self.makeHarness()

        await harness.model.reload()

        #expect(harness.model.repositories.isEmpty)
        #expect(harness.model.repositoriesMessage == "Salve o token do GitHub para escolher os repositórios.")
    }

    @Test("Organizações carregam todas desmarcadas e a contagem mostra N de M")
    func organizationsStartUnchecked() async {
        let harness = Self.makeHarness(tokens: [.vercel: "v", .github: "g"])

        await harness.model.reload()

        #expect(harness.model.organizations.map(\.login) == ["oparceiro", "pucpr-labs", "adote-um-vira-lata"])
        #expect(harness.model.monitoredOrganizationDraft.isEmpty)
        #expect(harness.model.checkedOrganizationCount == 0)
        #expect(harness.settings.monitoredOrganizations.isEmpty)

        harness.model.toggleOrganization("pucpr-labs")
        #expect(harness.model.isOrganizationMonitored("pucpr-labs"))
        #expect(harness.model.checkedOrganizationCount == 1)

        harness.model.toggleOrganization("pucpr-labs")
        #expect(harness.model.isOrganizationMonitored("pucpr-labs") == false)
        #expect(harness.model.checkedOrganizationCount == 0)
    }

    @Test("Organização marcada e salva persiste e volta ao reabrir a tela")
    func organizationChoicePersists() async {
        let harness = Self.makeHarness(tokens: [.vercel: "v", .github: "g"])
        await harness.model.reload()

        harness.model.toggleOrganization("oparceiro")
        await harness.model.save()

        #expect(harness.settings.monitoredOrganizations == ["oparceiro"])
        await harness.model.reload()
        #expect(harness.model.isOrganizationMonitored("oparceiro"))
        #expect(harness.model.checkedOrganizationCount == 1)
    }

    @Test("Erro ao listar organizações vira mensagem na seção e não derruba repositórios")
    func organizationListingErrorStaysInItsSection() async {
        let harness = Self.makeHarness(
            tokens: [.vercel: "v", .github: "g"],
            organizationsError: APIError.forbidden
        )

        await harness.model.reload()

        #expect(harness.model.organizations.isEmpty)
        #expect(harness.model.organizationsMessage != nil)
        #expect(harness.model.repositoriesMessage == nil)
        #expect(harness.model.repositories.count == 2)
    }
}

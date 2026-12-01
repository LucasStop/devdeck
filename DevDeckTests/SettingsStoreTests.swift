@testable import DevDeck
import Foundation
import Testing

@MainActor
@Suite("SettingsStore")
struct SettingsStoreTests {
    @Test("Padrões: intervalo 60 s, notificação ligada, abrir no login desligado, sem contas")
    func defaults() {
        let settings = SettingsStore(preferences: MemoryPreferences(), loginItem: FakeLoginItem())

        #expect(settings.refreshIntervalSeconds == 60)
        #expect(settings.refreshInterval == .seconds(60))
        #expect(settings.notifyOnFailure)
        #expect(settings.launchAtLogin == false)
        #expect(settings.accounts.isEmpty)
        #expect(settings.hasStoredAccounts == false)
        #expect(settings.selection(for: TestAccounts.github.id) == AccountSelection())
    }

    @Test("Contas e suas seleções persistem entre instâncias (simula reinício)")
    func accountsAndSelectionsSurviveRestart() {
        let preferences = MemoryPreferences()
        let first = makeSettings(preferences: preferences)
        first.setSelection(
            AccountSelection(repositories: ["LucasStop/devdeck"], organizations: ["pucpr-labs"]),
            for: TestAccounts.github.id
        )

        let restarted = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        #expect(restarted.accounts == [TestAccounts.github, TestAccounts.vercel])
        #expect(restarted.hasStoredAccounts)
        #expect(restarted.selection(for: TestAccounts.github.id).repositories == ["LucasStop/devdeck"])
        #expect(restarted.selection(for: TestAccounts.github.id).organizations == ["pucpr-labs"])
    }

    @Test("Seleção de cada conta é isolada: mudar uma não toca a outra do mesmo serviço")
    func selectionsAreIsolatedPerAccount() {
        let settings = makeSettings(accounts: [TestAccounts.github, TestAccounts.workGitHub])

        settings.setSelection(AccountSelection(repositories: ["lucas/site"]), for: TestAccounts.github.id)
        settings.setSelection(AccountSelection(repositories: ["empresa-x/api"]), for: TestAccounts.workGitHub.id)

        #expect(settings.selection(for: TestAccounts.github.id).repositories == ["lucas/site"])
        #expect(settings.selection(for: TestAccounts.workGitHub.id).repositories == ["empresa-x/api"])
        #expect(settings.accounts(for: .github).count == 2)
        #expect(settings.accounts(for: .vercel).isEmpty)
    }

    @Test("Remover a seleção de uma conta não afeta as outras")
    func removingSelectionKeepsOthers() {
        let settings = makeSettings(monitored: ["prj_site"], accounts: [TestAccounts.vercel, TestAccounts.workVercel])
        settings.setSelection(AccountSelection(projectIds: ["prj_api"]), for: TestAccounts.workVercel.id)

        settings.removeSelection(for: TestAccounts.vercel.id)

        #expect(settings.selection(for: TestAccounts.vercel.id) == AccountSelection())
        #expect(settings.selection(for: TestAccounts.workVercel.id).projectIds == ["prj_api"])
    }

    @Test("Preferências globais persistem entre instâncias (simula reinício)")
    func preferencesSurviveRestart() {
        let preferences = MemoryPreferences()
        let first = makeSettings(preferences: preferences)
        first.refreshIntervalSeconds = 120
        first.notifyOnFailure = false

        let restarted = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        #expect(restarted.refreshIntervalSeconds == 120)
        #expect(restarted.notifyOnFailure == false)
    }

    @Test("Abrir no login registra no sistema e persiste")
    func launchAtLoginRegistersAndPersists() throws {
        let preferences = MemoryPreferences()
        let loginItem = FakeLoginItem()
        let settings = SettingsStore(preferences: preferences, loginItem: loginItem)

        try settings.setLaunchAtLogin(true)

        #expect(loginItem.requests == [true])
        #expect(settings.launchAtLogin)
        #expect(SettingsStore(preferences: preferences, loginItem: loginItem).launchAtLogin)
    }

    @Test("Se o sistema recusar o login, a preferência não muda")
    func launchAtLoginFailureKeepsPreference() {
        let loginItem = FakeLoginItem()
        loginItem.error = FakeFailure()
        let settings = SettingsStore(preferences: MemoryPreferences(), loginItem: loginItem)

        #expect(throws: FakeFailure.self) {
            try settings.setLaunchAtLogin(true)
        }
        #expect(settings.launchAtLogin == false)
    }

    @Test("Time da Vercel fica na seleção da conta; nil volta a conta pessoal")
    func teamLivesInTheAccountSelection() {
        let settings = makeSettings(vercelTeamId: "team_x")
        #expect(settings.selection(for: TestAccounts.vercel.id).teamId == "team_x")

        settings.setSelection(AccountSelection(teamId: nil), for: TestAccounts.vercel.id)
        #expect(settings.selection(for: TestAccounts.vercel.id).teamId == nil)
    }
}

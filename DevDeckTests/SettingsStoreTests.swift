@testable import DevDeck
import Foundation
import Testing

@MainActor
@Suite("SettingsStore")
struct SettingsStoreTests {
    @Test("Padrões: intervalo 60 s, notificação ligada, abrir no login desligado, nada marcado, conta pessoal")
    func defaults() {
        let settings = makeSettings()

        #expect(settings.refreshIntervalSeconds == 60)
        #expect(settings.refreshInterval == .seconds(60))
        #expect(settings.notifyOnFailure)
        #expect(settings.launchAtLogin == false)
        #expect(settings.monitoredProjectIds.isEmpty)
        #expect(settings.monitoredRepositories.isEmpty)
        #expect(settings.monitoredOrganizations.isEmpty)
        #expect(settings.vercelTeamId == nil)
    }

    @Test("Organizações marcadas persistem entre instâncias e desmarcar tudo esvazia")
    func organizationsSurviveRestart() {
        let preferences = MemoryPreferences()
        let first = makeSettings(preferences: preferences)
        first.monitoredOrganizations = ["pucpr-labs", "oparceiro"]

        #expect(SettingsStore(preferences: preferences, loginItem: FakeLoginItem()).monitoredOrganizations
            == ["oparceiro", "pucpr-labs"])

        first.monitoredOrganizations = []
        #expect(SettingsStore(preferences: preferences, loginItem: FakeLoginItem()).monitoredOrganizations.isEmpty)
    }

    @Test("Preferências persistem entre instâncias (simula reinício)")
    func preferencesSurviveRestart() {
        let preferences = MemoryPreferences()
        let first = makeSettings(preferences: preferences)
        first.monitoredProjectIds = ["prj_site", "prj_api"]
        first.refreshIntervalSeconds = 120
        first.notifyOnFailure = false

        let restarted = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        #expect(restarted.monitoredProjectIds == ["prj_site", "prj_api"])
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

    @Test("Repositórios marcados e time persistem entre instâncias; time nil volta a conta pessoal")
    func repositoriesAndTeamSurviveRestart() {
        let preferences = MemoryPreferences()
        let first = makeSettings(preferences: preferences)
        first.monitoredRepositories = ["LucasStop/devdeck"]
        first.vercelTeamId = "team_x"

        let restarted = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())
        #expect(restarted.monitoredRepositories == ["LucasStop/devdeck"])
        #expect(restarted.vercelTeamId == "team_x")

        first.vercelTeamId = nil
        #expect(SettingsStore(preferences: preferences, loginItem: FakeLoginItem()).vercelTeamId == nil)
    }
}

@testable import DevDeck
import Foundation
import Testing

/// D16: reativar projetos silenciados nos Ajustes.
@MainActor
@Suite("Ajustes: projetos silenciados")
struct SettingsMutedTests {
    private let site = MutedProject.vercel(id: "prj_site", name: "site")
    private let app = MutedProject.eas(id: "app_1", name: "app-mobile")

    @Test("Silenciar guarda uma vez só e persiste")
    func muteIsStoredOnce() {
        let preferences = MemoryPreferences()
        let settings = makeSettings(preferences: preferences)

        settings.mute(site)
        settings.mute(site)

        #expect(settings.mutedProjects == [site])
        #expect(SettingsStore(preferences: preferences, loginItem: FakeLoginItem()).isMuted(site))
    }

    @Test("Reativar é rascunho até Salvar")
    func reactivateWaitsForSave() async {
        let harness = SettingsHarness.make()
        harness.settings.mutedProjects = [site, app]

        harness.model.reactivate(site)
        #expect(harness.model.mutedProjects == [app])
        #expect(harness.settings.mutedProjects == [site, app])

        await harness.model.save()
        #expect(harness.settings.mutedProjects == [app])
        #expect(harness.model.mutedProjects == [app])
    }

    @Test("Silenciado por notificação com os Ajustes abertos não se perde ao salvar")
    func mutedWhileOpenSurvivesSave() async {
        let harness = SettingsHarness.make()
        harness.settings.mutedProjects = [site]
        harness.model.reactivate(site)

        harness.settings.mute(app)
        await harness.model.save()

        #expect(harness.settings.mutedProjects == [app])
    }

    @Test("Cancelar descarta as reativações")
    func reloadDropsReactivations() async {
        let harness = SettingsHarness.make()
        harness.settings.mutedProjects = [site]
        harness.model.reactivate(site)

        await harness.model.reload()

        #expect(harness.model.mutedProjects == [site])
    }
}

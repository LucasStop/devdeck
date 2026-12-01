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
        monitored: Set<String> = []
    ) -> Harness {
        let keychain = FakeKeychainStore(tokens)
        let preferences = MemoryPreferences()
        let loginItem = FakeLoginItem()
        let settings = makeSettings(monitored: monitored, preferences: preferences, loginItem: loginItem)
        let saves = SaveCounter()
        let model = SettingsViewModel(
            keychain: keychain,
            settings: settings,
            vercel: FakeVercelClient(projects: vercelProjects),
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

    @Test("Desmarcar um projeto cria a lista explícita; marcar todos volta para vazia (todos)")
    func togglingProjectsNormalizesToAll() async {
        let harness = Self.makeHarness()
        await harness.model.reload()

        harness.model.toggleProject("prj_api")
        #expect(harness.model.monitoredDraft == ["prj_site"])
        #expect(harness.model.isMonitored("prj_api") == false)

        harness.model.toggleProject("prj_api")
        #expect(harness.model.monitoredDraft.isEmpty)
    }

    @Test("O último projeto marcado não pode ser desmarcado")
    func lastCheckedProjectStaysChecked() async {
        let harness = Self.makeHarness(monitored: ["prj_site"])
        await harness.model.reload()

        harness.model.toggleProject("prj_site")

        #expect(harness.model.monitoredDraft == ["prj_site"])
        #expect(harness.model.checkedCount == 1)
    }

    @Test("Seleção salva é restaurada ao reabrir a tela; rascunho não salvo é descartado")
    func reopeningDiscardsUnsavedDrafts() async {
        let harness = Self.makeHarness(monitored: ["prj_site"])
        await harness.model.reload()
        harness.model.intervalSeconds = 300
        harness.model.toggleProject("prj_api")

        await harness.model.reload()

        #expect(harness.model.monitoredDraft == ["prj_site"])
        #expect(harness.model.intervalSeconds == 60)
    }
}

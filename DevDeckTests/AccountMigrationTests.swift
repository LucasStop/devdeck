@testable import DevDeck
import Foundation
import Testing

/// Primeira abertura com contas (D07): token e seleções da versão de conta única viram a conta "Pessoal".
@MainActor
@Suite("AccountMigration")
struct AccountMigrationTests {
    /// Preferências e Keychain da versão antiga, com um token e seleção de cada serviço.
    private static func legacyPreferences() -> MemoryPreferences {
        let preferences = MemoryPreferences()
        preferences.set(["prj_site", "prj_api"], forKey: "monitoredProjectIds")
        preferences.set("team_x", forKey: "vercelTeamId")
        preferences.set(["LucasStop/devdeck"], forKey: "monitoredRepositories")
        preferences.set(["oparceiro"], forKey: "monitoredOrganizations")
        return preferences
    }

    private static let legacyTokens: [KeychainAccount: String] = [
        .legacyVercel: "vercel-antigo",
        .legacyGitHub: "github-antigo"
    ]

    @Test("Token e seleção antigos viram a conta Pessoal de cada serviço, sem perder nada")
    func legacyBecomesPessoal() throws {
        let preferences = Self.legacyPreferences()
        let keychain = FakeKeychainStore(Self.legacyTokens)
        let settings = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        try AccountMigration(settings: settings, keychain: keychain).runIfNeeded()

        #expect(settings.accounts.map(\.service) == [.github, .vercel])
        #expect(settings.accounts.allSatisfy { $0.label == "Pessoal" })
        let github = try #require(settings.accounts(for: .github).first)
        let vercel = try #require(settings.accounts(for: .vercel).first)
        #expect(settings.selection(for: vercel.id).projectIds == ["prj_site", "prj_api"])
        #expect(settings.selection(for: vercel.id).teamId == "team_x")
        #expect(settings.selection(for: github.id).repositories == ["LucasStop/devdeck"])
        #expect(settings.selection(for: github.id).organizations == ["oparceiro"])
        #expect(try keychain.read(for: github.keychainAccount) == "github-antigo")
        #expect(try keychain.read(for: vercel.keychainAccount) == "vercel-antigo")
    }

    @Test("Chaves antigas saem do Keychain e das preferências depois da migração")
    func legacyKeysAreCleared() throws {
        let preferences = Self.legacyPreferences()
        let keychain = FakeKeychainStore(Self.legacyTokens)
        let settings = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        try AccountMigration(settings: settings, keychain: keychain).runIfNeeded()

        #expect(try keychain.read(for: .legacyVercel) == nil)
        #expect(try keychain.read(for: .legacyGitHub) == nil)
        #expect(settings.legacySelection == nil)
    }

    @Test("Migração rodada de novo não duplica a conta")
    func rerunIsIdempotent() throws {
        let preferences = Self.legacyPreferences()
        let keychain = FakeKeychainStore(Self.legacyTokens)
        let settings = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())
        let migration = AccountMigration(settings: settings, keychain: keychain)

        try migration.runIfNeeded()
        let firstIDs = settings.accounts.map(\.id)
        try migration.runIfNeeded()

        #expect(settings.accounts.map(\.id) == firstIDs)
        #expect(settings.accounts.count == 2)
    }

    @Test("Sem dados antigos, a migração não cria contas")
    func noLegacyNoAccounts() throws {
        let settings = SettingsStore(preferences: MemoryPreferences(), loginItem: FakeLoginItem())

        try AccountMigration(settings: settings, keychain: FakeKeychainStore()).runIfNeeded()

        #expect(settings.accounts.isEmpty)
    }

    @Test("Só seleção antiga, sem token, cria a conta com a seleção e sem token")
    func selectionWithoutTokenCreatesAccount() throws {
        let preferences = MemoryPreferences()
        preferences.set(["prj_site"], forKey: "monitoredProjectIds")
        let settings = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())
        let keychain = FakeKeychainStore()

        try AccountMigration(settings: settings, keychain: keychain).runIfNeeded()

        let vercel = try #require(settings.accounts(for: .vercel).first)
        #expect(settings.selection(for: vercel.id).projectIds == ["prj_site"])
        #expect(try keychain.read(for: vercel.keychainAccount) == nil)
    }

    @Test("Falha ao ler o Keychain não deixa a migração pela metade: a próxima abertura roda de novo")
    func keychainFailureLeavesNothingHalfDone() throws {
        let preferences = Self.legacyPreferences()
        let failing = FakeKeychainStore(Self.legacyTokens, failingReads: [.legacyVercel])
        let settings = SettingsStore(preferences: preferences, loginItem: FakeLoginItem())

        #expect(throws: (any Error).self) {
            try AccountMigration(settings: settings, keychain: failing).runIfNeeded()
        }
        #expect(settings.hasStoredAccounts == false)
        #expect(settings.legacySelection != nil)

        let retry = FakeKeychainStore(Self.legacyTokens)
        try AccountMigration(settings: settings, keychain: retry).runIfNeeded()

        #expect(settings.accounts.count == 2)
        #expect(settings.legacySelection == nil)
    }
}

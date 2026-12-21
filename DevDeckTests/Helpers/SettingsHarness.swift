@testable import DevDeck
import Foundation

@MainActor
final class SaveCounter {
    var count = 0
}

/// Ajustes montados com contas de teste, fakes de rede e Keychain em memória.
/// Tokens das contas de teste: "vercel-secret-token", "github-secret-token", "work-token" (conta de trabalho).
@MainActor
struct SettingsHarness {
    static let vercelProjects = [
        VercelProject(id: "prj_site", name: "site-pucpr"),
        VercelProject(id: "prj_api", name: "api-pucpr")
    ]

    static let repositories = [
        GitHubRepository(id: 1, fullName: "LucasStop/devdeck"),
        GitHubRepository(id: 2, fullName: "LucasStop/ong-painel")
    ]

    static let organizations = [
        GitHubOrganization(id: 10, login: "oparceiro"),
        GitHubOrganization(id: 11, login: "pucpr-labs"),
        GitHubOrganization(id: 12, login: "adote-um-vira-lata")
    ]

    static let defaultTokens: [KeychainAccount: String] = [
        .vercel: "vercel-secret-token",
        .github: "github-secret-token"
    ]

    let model: SettingsViewModel
    let keychain: FakeKeychainStore
    let settings: SettingsStore
    let preferences: MemoryPreferences
    let loginItem: FakeLoginItem
    let saves: SaveCounter

    static func makeVercel(
        logins: [String: String] = ["vercel-secret-token": "lucas", "work-token": "time-x"]
    ) -> FakeVercelClient {
        FakeVercelClient(
            teams: [VercelTeam(id: "team_x", name: "Time da empresa")],
            projects: vercelProjects,
            logins: logins
        )
    }

    static func makeGitHub(
        logins: [String: String] = ["github-secret-token": "lucas", "work-token": "empresa-x"],
        organizationsError: (any Error)? = nil
    ) -> FakeGitHubClient {
        FakeGitHubClient(
            repositories: repositories,
            organizations: organizations,
            logins: logins,
            organizationsError: organizationsError
        )
    }

    static func make(
        tokens: [KeychainAccount: String] = defaultTokens,
        monitored: Set<String> = [],
        repositories monitoredRepositories: Set<String> = [],
        accounts: [Account] = [TestAccounts.github, TestAccounts.vercel],
        vercel: FakeVercelClient = makeVercel(),
        github: FakeGitHubClient = makeGitHub(),
        eas: FakeEASClient = FakeEASClient()
    ) -> SettingsHarness {
        let keychain = FakeKeychainStore(tokens)
        let preferences = MemoryPreferences()
        let loginItem = FakeLoginItem()
        let settings = makeSettings(
            monitored: monitored,
            repositories: monitoredRepositories,
            accounts: accounts,
            preferences: preferences,
            loginItem: loginItem
        )
        let saves = SaveCounter()
        let model = SettingsViewModel(
            keychain: keychain,
            settings: settings,
            vercel: vercel,
            github: github,
            eas: eas,
            onSaved: { saves.count += 1 }
        )
        return SettingsHarness(
            model: model,
            keychain: keychain,
            settings: settings,
            preferences: preferences,
            loginItem: loginItem,
            saves: saves
        )
    }
}

@testable import DevDeck
import Foundation

final class MemoryPreferences: PreferencesStorage {
    private(set) var values: [String: Any] = [:]

    func object(forKey key: String) -> Any? {
        values[key]
    }

    func set(_ value: Any?, forKey key: String) {
        if let value {
            values[key] = value
        } else {
            values.removeValue(forKey: key)
        }
    }
}

@MainActor
final class FakeLoginItem: LoginItemControlling {
    private(set) var requests: [Bool] = []
    var error: (any Error)?

    func setEnabled(_ enabled: Bool) throws {
        if let error { throw error }
        requests.append(enabled)
    }
}

/// Cria ajustes com as contas de teste. Monitorados (projetos da Vercel) e repositórios/orgs (GitHub)
/// vão para a seleção da conta de cada serviço, como a tela grava.
@MainActor
func makeSettings(
    monitored: Set<String> = [],
    repositories: Set<String> = [],
    organizations: Set<String> = [],
    vercelTeamId: String? = nil,
    accounts: [Account] = [TestAccounts.github, TestAccounts.vercel],
    preferences: MemoryPreferences = MemoryPreferences(),
    loginItem: FakeLoginItem = FakeLoginItem()
) -> SettingsStore {
    let settings = SettingsStore(preferences: preferences, loginItem: loginItem)
    settings.accounts = accounts
    settings.setSelection(
        AccountSelection(teamId: vercelTeamId, projectIds: monitored),
        for: TestAccounts.vercel.id
    )
    settings.setSelection(
        AccountSelection(repositories: repositories, organizations: organizations),
        for: TestAccounts.github.id
    )
    return settings
}

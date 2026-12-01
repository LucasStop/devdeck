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

@MainActor
func makeSettings(
    monitored: Set<String> = [],
    repositories: Set<String> = [],
    organizations: Set<String> = [],
    preferences: MemoryPreferences = MemoryPreferences(),
    loginItem: FakeLoginItem = FakeLoginItem()
) -> SettingsStore {
    let settings = SettingsStore(preferences: preferences, loginItem: loginItem)
    settings.monitoredProjectIds = monitored
    settings.monitoredRepositories = repositories
    settings.monitoredOrganizations = organizations
    return settings
}

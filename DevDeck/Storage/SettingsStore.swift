import Foundation

/// Leitura e escrita de preferências. `UserDefaults` cumpre; testes usam fake em memória.
/// Tokens nunca passam por aqui: ficam só no `KeychainStore`.
protocol PreferencesStorage: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: PreferencesStorage {}

@MainActor
final class SettingsStore {
    static let defaultRefreshIntervalSeconds = 60

    private enum Key {
        static let monitoredProjectIds = "monitoredProjectIds"
        static let monitoredRepositories = "monitoredRepositories"
        static let monitoredOrganizations = "monitoredOrganizations"
        static let vercelTeamId = "vercelTeamId"
        static let refreshIntervalSeconds = "refreshIntervalSeconds"
        static let notifyOnFailure = "notifyOnFailure"
        static let launchAtLogin = "launchAtLogin"
    }

    private let preferences: any PreferencesStorage
    private let loginItem: any LoginItemControlling

    init(
        preferences: any PreferencesStorage,
        loginItem: any LoginItemControlling = SMAppServiceLoginItem()
    ) {
        self.preferences = preferences
        self.loginItem = loginItem
    }

    /// Tudo desmarcado por padrão: fonte sem nada marcado não busca nada e não conta para o ícone.
    var monitoredProjectIds: Set<String> {
        get { Set(preferences.object(forKey: Key.monitoredProjectIds) as? [String] ?? []) }
        set { preferences.set(newValue.sorted(), forKey: Key.monitoredProjectIds) }
    }

    /// Repositórios marcados por `owner/repo` (full_name).
    var monitoredRepositories: Set<String> {
        get { Set(preferences.object(forKey: Key.monitoredRepositories) as? [String] ?? []) }
        set { preferences.set(newValue.sorted(), forKey: Key.monitoredRepositories) }
    }

    /// Organizações marcadas por login: todos os PRs abertos da org entram na fila, além dos repos marcados.
    var monitoredOrganizations: Set<String> {
        get { Set(preferences.object(forKey: Key.monitoredOrganizations) as? [String] ?? []) }
        set { preferences.set(newValue.sorted(), forKey: Key.monitoredOrganizations) }
    }

    /// Time da Vercel usado em projetos e deploys. nil = conta pessoal.
    var vercelTeamId: String? {
        get { preferences.object(forKey: Key.vercelTeamId) as? String }
        set { preferences.set(newValue, forKey: Key.vercelTeamId) }
    }

    var refreshIntervalSeconds: Int {
        get { preferences.object(forKey: Key.refreshIntervalSeconds) as? Int ?? Self.defaultRefreshIntervalSeconds }
        set { preferences.set(newValue, forKey: Key.refreshIntervalSeconds) }
    }

    var refreshInterval: Duration { .seconds(refreshIntervalSeconds) }

    var notifyOnFailure: Bool {
        get { preferences.object(forKey: Key.notifyOnFailure) as? Bool ?? true }
        set { preferences.set(newValue, forKey: Key.notifyOnFailure) }
    }

    var launchAtLogin: Bool {
        preferences.object(forKey: Key.launchAtLogin) as? Bool ?? false
    }

    /// Registra no sistema antes de persistir: se o sistema recusar, a preferência não muda.
    func setLaunchAtLogin(_ enabled: Bool) throws {
        try loginItem.setEnabled(enabled)
        preferences.set(enabled, forKey: Key.launchAtLogin)
    }
}

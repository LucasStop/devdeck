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
        static let accounts = "accounts"
        static let accountSelections = "accountSelections"
        static let servers = "servers"
        static let hostKeys = "sshHostKeys"
        static let pinnedServers = "pinnedServers"
        static let mutedProjects = "mutedProjects"
        static let refreshIntervalSeconds = "refreshIntervalSeconds"
        static let notifyOnFailure = "notifyOnFailure"
        static let launchAtLogin = "launchAtLogin"
        // Chaves da versão de conta única. Só a migração lê e apaga.
        static let legacyMonitoredProjectIds = "monitoredProjectIds"
        static let legacyMonitoredRepositories = "monitoredRepositories"
        static let legacyMonitoredOrganizations = "monitoredOrganizations"
        static let legacyVercelTeamId = "vercelTeamId"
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

    /// Contas dos dois serviços, na ordem em que foram adicionadas. Vazio até a migração rodar.
    var accounts: [Account] {
        get { loadJSON([Account].self, key: Key.accounts) ?? [] }
        set { saveJSON(newValue, key: Key.accounts) }
    }

    /// Lista de contas já foi gravada (mesmo vazia): a migração não roda de novo.
    var hasStoredAccounts: Bool {
        preferences.object(forKey: Key.accounts) != nil
    }

    func accounts(for service: AccountService) -> [Account] {
        accounts.filter { $0.service == service }
    }

    func account(id: UUID) -> Account? {
        accounts.first { $0.id == id }
    }

    /// Seleção de uma conta. Conta sem seleção gravada = nada marcado.
    func selection(for accountId: UUID) -> AccountSelection {
        storedSelections[accountId.uuidString] ?? AccountSelection()
    }

    func setSelection(_ selection: AccountSelection, for accountId: UUID) {
        var all = storedSelections
        all[accountId.uuidString] = selection
        saveJSON(all, key: Key.accountSelections)
    }

    func removeSelection(for accountId: UUID) {
        var all = storedSelections
        all.removeValue(forKey: accountId.uuidString)
        saveJSON(all, key: Key.accountSelections)
    }

    /// Seleção da versão de conta única (chaves antigas). nil se nenhuma chave antiga existe.
    var legacySelection: AccountSelection? {
        let projects = preferences.object(forKey: Key.legacyMonitoredProjectIds) as? [String]
        let repositories = preferences.object(forKey: Key.legacyMonitoredRepositories) as? [String]
        let organizations = preferences.object(forKey: Key.legacyMonitoredOrganizations) as? [String]
        let teamId = preferences.object(forKey: Key.legacyVercelTeamId) as? String
        guard projects != nil || repositories != nil || organizations != nil || teamId != nil else { return nil }
        return AccountSelection(
            teamId: teamId,
            projectIds: Set(projects ?? []),
            repositories: Set(repositories ?? []),
            organizations: Set(organizations ?? [])
        )
    }

    func clearLegacySelection() {
        for key in [
            Key.legacyMonitoredProjectIds,
            Key.legacyMonitoredRepositories,
            Key.legacyMonitoredOrganizations,
            Key.legacyVercelTeamId
        ] {
            preferences.set(nil, forKey: key)
        }
    }

    var servers: [Server] {
        get { loadJSON([Server].self, key: Key.servers) ?? [] }
        set { saveJSON(newValue, key: Key.servers) }
    }

    /// Chave pública fixada no primeiro uso. Trocar host ou porta fixa de novo.
    func hostKey(for serverId: UUID, target: SSHEndpoint) -> String? {
        hostKeys[Self.hostKeyID(serverId, target)]
    }

    func setHostKey(_ hostKey: String, for serverId: UUID, target: SSHEndpoint) {
        var all = hostKeys
        all[Self.hostKeyID(serverId, target)] = hostKey
        saveJSON(all, key: Key.hostKeys)
    }

    func removeHostKeys(for serverId: UUID) {
        saveJSON(hostKeys.filter { !$0.key.hasPrefix(serverId.uuidString) }, key: Key.hostKeys)
    }

    private var hostKeys: [String: String] {
        loadJSON([String: String].self, key: Key.hostKeys) ?? [:]
    }

    private static func hostKeyID(_ serverId: UUID, _ target: SSHEndpoint) -> String {
        "\(serverId.uuidString)|\(target.host):\(target.port)"
    }

    /// Servidores que ficam sempre abertos no popover.
    var pinnedServers: Set<UUID> {
        get { loadJSON(Set<UUID>.self, key: Key.pinnedServers) ?? [] }
        set { saveJSON(newValue, key: Key.pinnedServers) }
    }

    /// Projetos sem aviso de falha (D05 v2). O popover continua mostrando tudo.
    var mutedProjects: [MutedProject] {
        get { loadJSON([MutedProject].self, key: Key.mutedProjects) ?? [] }
        set { saveJSON(newValue, key: Key.mutedProjects) }
    }

    func isMuted(_ project: MutedProject) -> Bool {
        mutedProjects.contains { $0.key == project.key }
    }

    func mute(_ project: MutedProject) {
        guard !isMuted(project) else { return }
        mutedProjects.append(project)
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

    private var storedSelections: [String: AccountSelection] {
        loadJSON([String: AccountSelection].self, key: Key.accountSelections) ?? [:]
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = preferences.object(forKey: key) as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func saveJSON<T: Encodable>(_ value: T, key: String) {
        preferences.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

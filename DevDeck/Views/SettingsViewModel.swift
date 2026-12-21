import Foundation
import Observation

/// Estado do token de uma conta na lista de Ajustes.
enum AccountTokenState: Equatable, Sendable {
    case notConfigured
    case saved
    /// O token salvo não validou no login: a linha mostra "token inválido".
    case invalid
}

/// Ajustes (D07). Edita rascunhos e só grava no `Save`: contas (adicionar, remover, rótulo), tokens e a seleção de cada conta.
/// Tokens vão para o Keychain e nunca voltam para a tela. Tudo começa desmarcado.
@MainActor
@Observable
final class SettingsViewModel {
    static let intervalRange = 15...3_600
    static let intervalStep = 15

    var intervalSeconds = SettingsStore.defaultRefreshIntervalSeconds
    var launchAtLogin = false
    var notifyOnFailure = true
    var projectSearch = ""
    var repositorySearch = ""

    /// Contas em edição, dos dois serviços, na ordem da lista. Só chegam ao `SettingsStore` no `save()`.
    private(set) var accounts: [Account] = []
    /// Contas removidas no rascunho: token e seleção saem no `save()`.
    private(set) var removedAccounts: [Account] = []
    private(set) var selectedGitHubAccountID: UUID?
    private(set) var selectedVercelAccountID: UUID?
    private(set) var tokenDrafts: [UUID: String] = [:]
    var selectionDrafts: [UUID: AccountSelection] = [:]
    private(set) var tokenStates: [UUID: AccountTokenState] = [:]

    var organizations: [GitHubOrganization] = []
    var organizationsMessage: String?
    var isLoadingOrganizations = false
    var repositories: [GitHubRepository] = []
    var repositoriesMessage: String?
    var isLoadingRepositories = false
    var teams: [VercelTeam] = []
    var teamsMessage: String?
    var projects: [VercelProject] = []
    var projectsMessage: String?
    var isLoadingProjects = false
    var easProjects: [EASProject] = []
    var easProjectsMessage: String?
    var isLoadingEASProjects = false
    private(set) var selectedEASAccountID: UUID?
    var servers: [Server] = []
    var selectedServerID: UUID?
    /// Senha ou chave digitada, por servidor. Só vai para o Keychain no `save()`.
    var serverSecretDrafts: [UUID: String] = [:]
    var sshSecretDrafts: [UUID: String] = [:]
    var connectionTests: [UUID: ConnectionTest] = [:]
    private(set) var errorMessage: String?
    let tokenTools = TokenTools()
    let mutedDraft = MutedDraft()

    let keychain: any KeychainStore
    let settings: SettingsStore
    let vercel: any VercelClientProtocol
    let github: any GitHubClientProtocol
    let eas: any EASClientProtocol
    let healthChecker: any HTTPHealthChecking
    let sftpChecker: any SFTPHealthChecking
    let sshRunner: any SSHCommandRunning
    private let onSaved: @MainActor () -> Void

    init(
        keychain: any KeychainStore,
        settings: SettingsStore,
        vercel: any VercelClientProtocol,
        github: any GitHubClientProtocol,
        eas: any EASClientProtocol = EASClient(),
        healthChecker: any HTTPHealthChecking = HTTPHealthChecker(),
        sftpChecker: any SFTPHealthChecking = SFTPHealthChecker(),
        sshRunner: any SSHCommandRunning = SSHCommandRunner(),
        onSaved: @escaping @MainActor () -> Void
    ) {
        self.healthChecker = healthChecker
        self.sftpChecker = sftpChecker
        self.sshRunner = sshRunner
        self.eas = eas
        self.keychain = keychain
        self.settings = settings
        self.vercel = vercel
        self.github = github
        self.onSaved = onSaved
        resetDrafts()
        refreshTokenStates()
    }

    /// Ao abrir a tela: descarta rascunhos não salvos, completa o login das contas que ainda não o têm
    /// e carrega as listas das contas selecionadas.
    func reload() async {
        resetDrafts()
        await resolveMissingLogins()
        await resolveMissingPhotos()
        refreshTokenStates()
        await loadLists(for: .vercel)
        await loadLists(for: .github)
        await loadLists(for: .eas)
    }

    // MARK: - Contas

    func accounts(for service: AccountService) -> [Account] {
        accounts.filter { $0.service == service }
    }

    /// Conta que o painel do serviço mostra (token, seleção e listas). nil se não há conta.
    func selectedAccount(for service: AccountService) -> Account? {
        let id = selectedID(for: service)
        return accounts.first { $0.id == id }
    }

    func tokenState(for accountID: UUID) -> AccountTokenState {
        tokenStates[accountID] ?? .notConfigured
    }

    /// Troca a conta do painel e recarrega as listas dela.
    func selectAccount(_ id: UUID) async {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        setSelectedID(id, for: account.service)
        await loadLists(for: account.service)
    }

    /// Conta nova no rascunho, já selecionada. Sem token, o painel pede o token.
    func addAccount(_ service: AccountService) async {
        let account = Account(id: UUID(), service: service, label: "Nova conta", login: nil)
        accounts.append(account)
        selectionDrafts[account.id] = AccountSelection()
        await selectAccount(account.id)
    }

    /// Remove a conta no rascunho. Token e seleção só saem no `save()`.
    func removeAccount(_ id: UUID) async {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        accounts.removeAll { $0.id == id }
        removedAccounts.append(account)
        forgetTokenState(for: id)
        selectionDrafts[id] = nil
        guard selectedID(for: account.service) == id else { return }
        setSelectedID(accounts(for: account.service).first?.id, for: account.service)
        await loadLists(for: account.service)
    }

    func setLabel(_ label: String, for id: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[index].label = label
    }

    func tokenDraft(for id: UUID) -> String {
        tokenDrafts[id] ?? ""
    }

    // MARK: - Gravação

    /// Ordem: token novo no Keychain (falha para aqui, nada mais muda), validação do login, depois contas e seleções.
    func save() async {
        errorMessage = serverError
        guard errorMessage == nil else { return }
        let typed: [(account: Account, token: String)] = accounts.compactMap { account in
            let token = (tokenDrafts[account.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return token.isEmpty ? nil : (account, token)
        }
        do {
            for entry in typed {
                try keychain.save(entry.token, for: entry.account.keychainAccount)
            }
            for account in removedAccounts {
                try keychain.delete(for: account.keychainAccount)
            }
            try saveServerSecrets()
        } catch {
            errorMessage = "Não deu para salvar o token no Keychain. Tente de novo."
            refreshTokenStates()
            return
        }

        for entry in typed {
            do {
                let login = try await fetchLogin(for: entry.account.service, token: entry.token)
                setLogin(login, for: entry.account.id)
                tokenStates[entry.account.id] = .saved
            } catch {
                tokenStates[entry.account.id] = .invalid
            }
        }
        clearTokenState()

        commitAccounts()
        await resolveMissingPhotos()

        commitServers()
        commitMuted()
        settings.refreshIntervalSeconds = intervalSeconds
        settings.notifyOnFailure = notifyOnFailure
        if launchAtLogin != settings.launchAtLogin {
            do {
                try settings.setLaunchAtLogin(launchAtLogin)
            } catch {
                errorMessage = "Não deu para mudar a abertura no login. Tente de novo."
                launchAtLogin = settings.launchAtLogin
            }
        }

        await loadLists(for: .vercel)
        await loadLists(for: .github)
        await loadLists(for: .eas)
        onSaved()
    }

    // MARK: - Estado interno

    private func commitAccounts() {
        for account in removedAccounts {
            settings.removeSelection(for: account.id)
        }
        for account in accounts {
            settings.setSelection(selectionDrafts[account.id] ?? AccountSelection(), for: account.id)
        }
        settings.accounts = accounts
        removedAccounts = []
        refreshTokenStates()
    }

    private func resetDrafts() {
        accounts = settings.accounts
        removedAccounts = []
        tokenDrafts = [:]
        selectionDrafts = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, settings.selection(for: $0.id)) })
        selectedGitHubAccountID = validSelection(selectedGitHubAccountID, for: .github)
        selectedVercelAccountID = validSelection(selectedVercelAccountID, for: .vercel)
        selectedEASAccountID = validSelection(selectedEASAccountID, for: .eas)
        intervalSeconds = settings.refreshIntervalSeconds
        servers = settings.servers
        launchAtLogin = settings.launchAtLogin
        notifyOnFailure = settings.notifyOnFailure
        projectSearch = ""
        repositorySearch = ""
        errorMessage = nil
        tokenTools.reset()
        mutedDraft.reset()
    }

    /// Login das contas salvas antes desta versão (migração) ou sem validação ainda.
    private func resolveMissingLogins() async {
        var changed = false
        for account in accounts where account.login == nil {
            guard let token = readToken(for: account),
                  let login = try? await fetchLogin(for: account.service, token: token) else { continue }
            setLogin(login, for: account.id)
            changed = true
        }
        if changed {
            settings.accounts = accounts
        }
    }

    private func refreshTokenStates() {
        var states: [UUID: AccountTokenState] = [:]
        for account in accounts {
            guard readToken(for: account) != nil else {
                states[account.id] = .notConfigured
                continue
            }
            states[account.id] = tokenStates[account.id] == .invalid ? .invalid : .saved
        }
        tokenStates = states
    }

    func fetchLogin(for service: AccountService, token: String) async throws -> String {
        switch service {
        case .github: try await github.fetchLogin(token: token)
        case .vercel: try await vercel.fetchLogin(token: token)
        case .eas: try await eas.fetchLogin(token: token)
        }
    }

    func readToken(for account: Account) -> String? {
        try? keychain.read(for: account.keychainAccount)
    }

    private func selectedID(for service: AccountService) -> UUID? {
        switch service {
        case .github: selectedGitHubAccountID
        case .vercel: selectedVercelAccountID
        case .eas: selectedEASAccountID
        }
    }

    private func setSelectedID(_ id: UUID?, for service: AccountService) {
        switch service {
        case .github: selectedGitHubAccountID = id
        case .vercel: selectedVercelAccountID = id
        case .eas: selectedEASAccountID = id
        }
    }

    /// Mantém a conta selecionada se ainda existe; senão, a primeira do serviço.
    private func validSelection(_ current: UUID?, for service: AccountService) -> UUID? {
        let ofService = accounts(for: service)
        if let current, ofService.contains(where: { $0.id == current }) { return current }
        return ofService.first?.id
    }
}

// Fora do corpo da classe (limite de tamanho), no mesmo arquivo por causa do `private(set)`.
extension SettingsViewModel {
    func setPhoto(_ photo: String, for id: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[index].photoURL = photo
        settings.accounts = settings.accounts.map { saved in
            var saved = saved
            if saved.id == id { saved.photoURL = photo }
            return saved
        }
    }
}

extension SettingsViewModel {
    /// Token digitado. Editar apaga o resultado do último teste.
    func setTokenDraft(_ value: String, for id: UUID) {
        tokenDrafts[id] = value
        tokenTools.tests[id] = nil
        tokenTools.attempts[id] = nil
    }
}

// Estado do token ao salvar, remover ou trocar de conta; no mesmo arquivo por causa do `private(set)`.
extension SettingsViewModel {
    /// Depois de "Aplicar": rascunhos, tokens revelados e resultados de teste somem.
    fileprivate func clearTokenState() {
        tokenDrafts = [:]
        tokenTools.reset()
    }

    fileprivate func forgetTokenState(for id: UUID) {
        tokenDrafts[id] = nil
        tokenTools.forget(id)
    }

    /// Token novo pode ser de outra conta da Expo: a foto antiga sai e `resolveMissingPhotos` busca de novo.
    fileprivate func setLogin(_ login: String, for id: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[index].login = login
        if accounts[index].service == .eas { accounts[index].photoURL = nil }
    }
}

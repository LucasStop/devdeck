import Foundation
import Observation

/// Ajustes (D04). Edita rascunhos e só grava no `Save`. Tokens vão para o Keychain e nunca voltam para a tela.
@MainActor
@Observable
final class SettingsViewModel {
    static let intervalRange = 15...3_600
    static let intervalStep = 15

    var vercelDraft = ""
    var githubDraft = ""
    var intervalSeconds = SettingsStore.defaultRefreshIntervalSeconds
    var launchAtLogin = false
    var notifyOnFailure = true

    private(set) var monitoredDraft: Set<String> = []
    private(set) var projects: [VercelProject] = []
    private(set) var projectsMessage: String?
    private(set) var isLoadingProjects = false
    private(set) var savedTokens: Set<KeychainAccount> = []
    private(set) var errorMessage: String?

    private let keychain: any KeychainStore
    private let settings: SettingsStore
    private let vercel: any VercelClientProtocol
    private let onSaved: @MainActor () -> Void

    init(
        keychain: any KeychainStore,
        settings: SettingsStore,
        vercel: any VercelClientProtocol,
        onSaved: @escaping @MainActor () -> Void
    ) {
        self.keychain = keychain
        self.settings = settings
        self.vercel = vercel
        self.onSaved = onSaved
        resetDrafts()
        refreshSavedTokens()
    }

    /// Ao abrir a tela: descarta rascunhos não salvos e carrega a lista de projetos da Vercel.
    func reload() async {
        resetDrafts()
        refreshSavedTokens()
        await loadProjects()
    }

    func isMonitored(_ id: String) -> Bool {
        monitoredDraft.isEmpty || monitoredDraft.contains(id)
    }

    /// Quantos projetos estão marcados agora. Com um só, ele não pode ser desmarcado.
    var checkedCount: Int {
        projects.filter { isMonitored($0.id) }.count
    }

    /// Lista vazia = todos. Marcar tudo volta para a lista vazia, para projetos novos entrarem sozinhos.
    func toggleProject(_ id: String) {
        var selection = monitoredDraft.isEmpty ? Set(projects.map(\.id)) : monitoredDraft
        if selection.contains(id) {
            guard selection.count > 1 else { return }
            selection.remove(id)
        } else {
            selection.insert(id)
        }
        monitoredDraft = selection == Set(projects.map(\.id)) ? [] : selection
    }

    func save() async {
        errorMessage = nil
        let vercelChanged = !vercelDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        do {
            for (account, draft) in [(KeychainAccount.vercel, vercelDraft), (.github, githubDraft)]
            where !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try keychain.save(draft, for: account)
            }
        } catch {
            errorMessage = "Não deu para salvar o token no Keychain. Tente de novo."
            refreshSavedTokens()
            return
        }
        vercelDraft = ""
        githubDraft = ""
        refreshSavedTokens()
        if vercelChanged { await loadProjects() }

        settings.monitoredProjectIds = normalized(monitoredDraft)
        monitoredDraft = settings.monitoredProjectIds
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
        onSaved()
    }

    private func loadProjects() async {
        projectsMessage = nil
        guard let token = try? keychain.read(for: .vercel) else {
            projects = []
            projectsMessage = "Salve o token da Vercel para escolher os projetos."
            return
        }
        isLoadingProjects = true
        defer { isLoadingProjects = false }
        do {
            projects = try await vercel.fetchProjects(token: token)
        } catch {
            projects = []
            projectsMessage = SourceFailureMessage.text(resource: "os projetos", tokenOwner: "da Vercel", error: error)
        }
    }

    private func resetDrafts() {
        vercelDraft = ""
        githubDraft = ""
        intervalSeconds = settings.refreshIntervalSeconds
        launchAtLogin = settings.launchAtLogin
        notifyOnFailure = settings.notifyOnFailure
        monitoredDraft = settings.monitoredProjectIds
        errorMessage = nil
    }

    private func refreshSavedTokens() {
        savedTokens = Set(KeychainAccount.allCases.filter { (try? keychain.read(for: $0)) != nil })
    }

    private func normalized(_ selection: Set<String>) -> Set<String> {
        selection == Set(projects.map(\.id)) ? [] : selection
    }
}

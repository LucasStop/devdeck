import SwiftUI

@main
struct DevDeckApp: App {
    @State private var store: StatusStore
    private let scheduler: PollingScheduler
    private let settingsModel: SettingsViewModel
    private let responder: NotificationResponder

    init() {
        let keychain = AppKeychain.make()
        let vercel = VercelClient()
        let github = GitHubClient()
        let settings = SettingsStore(preferences: UserDefaults.standard)
        // Primeira abertura com contas: token e seleções de antes viram a conta "Pessoal". Se o Keychain falhar, tenta de novo.
        try? AccountMigration(settings: settings, keychain: keychain).runIfNeeded()
        let store = StatusStore(
            keychain: keychain,
            vercel: vercel,
            github: github,
            settings: settings,
            notifications: NotificationService(),
            history: ServerHistory(fileURL: ServerHistory.defaultFileURL)
        )
        let scheduler = PollingScheduler(interval: settings.refreshInterval) { await store.refresh() }
        _store = State(initialValue: store)
        self.scheduler = scheduler
        responder = NotificationResponder(settings: settings)
        responder.install()
        // Salvar reinicia o ciclo: o refresh roda agora e o novo intervalo passa a valer.
        settingsModel = SettingsViewModel(keychain: keychain, settings: settings, vercel: vercel, github: github) {
            scheduler.setInterval(settings.refreshInterval)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(store: store)
        } label: {
            MenuBarStatusIcon(status: store.status)
                .task { scheduler.start() }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: settingsModel)
        }
        .defaultSize(width: 560, height: 720)
        .windowResizability(.contentMinSize)
    }
}

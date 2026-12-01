import SwiftUI

@main
struct DevDeckApp: App {
    @State private var store: StatusStore
    private let scheduler: PollingScheduler

    init() {
        let store = StatusStore(
            keychain: SystemKeychainStore(),
            vercel: VercelClient(),
            github: GitHubClient()
        )
        _store = State(initialValue: store)
        scheduler = PollingScheduler { await store.refresh() }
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
            EmptyView()
        }
    }
}

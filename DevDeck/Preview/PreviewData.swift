#if DEBUG
import Foundation
import os

/// Dados e clientes fake exclusivos para SwiftUI Previews (somente em DEBUG).
/// Nunca toca o Keychain real, o domínio de defaults real do app, `SMAppService` ou a rede.
@MainActor
enum PreviewData {
    static let previewSuiteName = "devdeck.preview"
    static let buildingDeploymentID = "dpl_preview_building"

    private static let githubPersonalAccount = Account(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID(),
        service: .github,
        label: "Pessoal",
        login: "lucasstop"
    )
    private static let githubWorkAccount = Account(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID(),
        service: .github,
        label: "Trabalho",
        login: "lucas-acme"
    )
    private static let vercelPersonalAccount = Account(
        id: UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID(),
        service: .vercel,
        label: "Pessoal",
        login: "lucasstop"
    )

    static func makeSettingsStore(configure: (SettingsStore) -> Void = { _ in }) -> SettingsStore {
        let preferences: any PreferencesStorage
        if let defaults = UserDefaults(suiteName: previewSuiteName) {
            defaults.removePersistentDomain(forName: previewSuiteName)
            preferences = defaults
        } else {
            preferences = PreviewPreferencesStorage()
        }
        let store = SettingsStore(preferences: preferences, loginItem: PreviewLoginItem())
        configure(store)
        return store
    }

    static func makePopulatedStore() -> StatusStore {
        let keychain = makeKeychain(accounts: [
            (vercelPersonalAccount, "preview-vercel-token"),
            (githubPersonalAccount, "preview-github-token")
        ])
        let settings = makeSettingsStore { store in
            store.accounts = [vercelPersonalAccount, githubPersonalAccount]
            store.setSelection(
                AccountSelection(projectIds: ["prj_web", "prj_api", "prj_docs"]),
                for: vercelPersonalAccount.id
            )
            store.setSelection(
                AccountSelection(
                    repositories: ["lucasstop/devdeck", "acme/platform-api"],
                    organizations: ["acme-eng"]
                ),
                for: githubPersonalAccount.id
            )
        }
        return StatusStore(
            keychain: keychain,
            vercel: PreviewVercelClient.populated(),
            github: PreviewGitHubClient.populated(),
            settings: settings
        )
    }

    static func makeUnconfiguredStore() -> StatusStore {
        StatusStore(
            keychain: PreviewKeychainStore(),
            vercel: PreviewVercelClient.empty(),
            github: PreviewGitHubClient.empty(),
            settings: makeSettingsStore()
        )
    }

    static func makeEmptyStore() -> StatusStore {
        makeSingleAccountStore(
            vercel: PreviewVercelClient.empty(),
            github: PreviewGitHubClient.empty()
        )
    }

    /// Aba Workflows com um repositório sem permissão e o outro com execuções.
    static func makeWorkflowPartialErrorStore() -> StatusStore {
        let store = makePopulatedStore()
        return StatusStore(
            keychain: store.keychain,
            vercel: PreviewVercelClient.populated(),
            github: PreviewGitHubClient.populated(
                workflowErrors: ["acme/platform-api": APIError.rateLimited(retryAfter: 60)]
            ),
            settings: store.settings
        )
    }

    static func makeErrorStore() -> StatusStore {
        makeSingleAccountStore(
            vercel: PreviewVercelClient.failing(APIError.unauthorized),
            github: PreviewGitHubClient.failing(APIError.serverError(statusCode: 503))
        )
    }

    static let mutedProjects = [
        MutedProject.vercel(id: "prj_docs", name: "docs-site"),
        MutedProject.eas(id: PreviewEASClient.project.id, name: PreviewEASClient.project.name)
    ]

    static func makeSettingsViewModel(muted: [MutedProject] = mutedProjects) -> SettingsViewModel {
        let keychain = makeKeychain(accounts: [
            (githubPersonalAccount, "preview-github-personal"),
            (githubWorkAccount, "preview-github-work"),
            (vercelPersonalAccount, "preview-vercel-personal"),
            (easAccount, "preview-eas-personal")
        ])
        let settings = makeSettingsStore { store in
            store.accounts = [githubPersonalAccount, githubWorkAccount, vercelPersonalAccount, easAccount]
            store.setSelection(AccountSelection(projectIds: [PreviewEASClient.project.id]), for: easAccount.id)
            store.setSelection(
                AccountSelection(repositories: ["lucasstop/devdeck"], organizations: ["devdeck-org"]),
                for: githubPersonalAccount.id
            )
            store.setSelection(
                AccountSelection(
                    repositories: ["acme/platform-api", "acme/design-system"],
                    organizations: ["acme-eng"]
                ),
                for: githubWorkAccount.id
            )
            store.setSelection(
                AccountSelection(projectIds: ["prj_web", "prj_api", "prj_docs"]),
                for: vercelPersonalAccount.id
            )
            store.servers = servers
            store.refreshIntervalSeconds = 60
            store.notifyOnFailure = true
            store.mutedProjects = muted
        }
        return SettingsViewModel(
            keychain: keychain,
            settings: settings,
            vercel: PreviewVercelClient.populated(),
            github: PreviewGitHubClient.populated(),
            eas: PreviewEASClient(),
            healthChecker: PreviewHealthChecker(),
            sftpChecker: PreviewSFTPChecker(),
            sshRunner: PreviewSSHRunner(),
            onSaved: {}
        )
    }

    private static func makeSingleAccountStore(
        vercel: PreviewVercelClient,
        github: PreviewGitHubClient
    ) -> StatusStore {
        let keychain = makeKeychain(accounts: [
            (vercelPersonalAccount, "preview-vercel-token"),
            (githubPersonalAccount, "preview-github-token")
        ])
        let settings = makeSettingsStore { store in
            store.accounts = [vercelPersonalAccount, githubPersonalAccount]
            store.setSelection(AccountSelection(projectIds: ["prj_web"]), for: vercelPersonalAccount.id)
            store.setSelection(AccountSelection(repositories: ["lucasstop/devdeck"]), for: githubPersonalAccount.id)
        }
        return StatusStore(keychain: keychain, vercel: vercel, github: github, settings: settings)
    }

    private static func makeKeychain(accounts: [(Account, String)]) -> PreviewKeychainStore {
        let keychain = PreviewKeychainStore()
        for (account, token) in accounts {
            try? keychain.save(token, for: account.keychainAccount)
        }
        return keychain
    }

    static func url(_ string: String) -> URL {
        URL(string: string) ?? URL(fileURLWithPath: "/")
    }
}

// MARK: - Fakes em memória para previews

final class PreviewKeychainStore: KeychainStore, Sendable {
    private let storage = OSAllocatedUnfairLock(initialState: [KeychainAccount: String]())

    func save(_ token: String, for account: KeychainAccount) throws { storage.withLock { $0[account] = token } }
    func read(for account: KeychainAccount) throws -> String? { storage.withLock { $0[account] } }
    func delete(for account: KeychainAccount) throws { storage.withLock { _ = $0.removeValue(forKey: account) } }
}

private final class PreviewPreferencesStorage: PreferencesStorage {
    private var values: [String: Any] = [:]

    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
}

@MainActor
private struct PreviewLoginItem: LoginItemControlling {
    func setEnabled(_ enabled: Bool) throws {}
}

struct PreviewVercelClient: VercelClientProtocol, Sendable {
    let teams: [VercelTeam]
    let projects: [VercelProject]
    let deploymentsByProject: [String: [Deployment]]
    let buildEventsByDeployment: [String: [BuildLogEvent]]
    let login: String
    let error: (any Error)?

    func fetchTeams(token: String) async throws -> [VercelTeam] {
        if let error { throw error } else { return teams }
    }

    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject] {
        if let error { throw error } else { return projects }
    }

    func fetchDeployments(
        projectId: String,
        token: String,
        teamId: String?,
        limit: Int
    ) async throws -> [Deployment] {
        if let error { throw error }
        return Array((deploymentsByProject[projectId] ?? []).prefix(limit))
    }

    func fetchBuildEvents(deploymentId: String, token: String, teamId: String?) async throws -> [BuildLogEvent] {
        if let error { throw error } else { return buildEventsByDeployment[deploymentId] ?? [] }
    }

    func fetchLogin(token: String) async throws -> String {
        if let error { throw error } else { return login }
    }

    @MainActor
    static func populated(now: Date = Date()) -> PreviewVercelClient {
        PreviewVercelClient(
            teams: [VercelTeam(id: "team_acme", name: "Acme Corp")],
            projects: [
                VercelProject(id: "prj_web", name: "web-app"),
                VercelProject(id: "prj_api", name: "checkout-api"),
                VercelProject(id: "prj_docs", name: "docs-portal"),
                VercelProject(id: "prj_landing", name: "landing-page")
            ],
            deploymentsByProject: sampleDeployments(now: now),
            buildEventsByDeployment: [
                PreviewData.buildingDeploymentID: [
                    BuildLogEvent(createdAt: now.addingTimeInterval(-85), text: "Cloning github.com/lucasstop/docs"),
                    BuildLogEvent(createdAt: now.addingTimeInterval(-60), text: "Running \"yarn build\""),
                    BuildLogEvent(createdAt: now.addingTimeInterval(-20), text: "Deploying outputs")
                ]
            ],
            login: "lucasstop",
            error: nil
        )
    }

    @MainActor
    private static func sampleDeployments(now: Date) -> [String: [Deployment]] {
        let docsPrevious = Deployment(
            id: "dpl_preview_docs_prev", projectId: "prj_docs", projectName: "docs-portal",
            state: .ready, branch: "main", createdAt: now.addingTimeInterval(-3_600),
            url: PreviewData.url("https://vercel.com/lucasstop/docs-portal/prev"),
            buildingAt: now.addingTimeInterval(-3_590), readyAt: now.addingTimeInterval(-3_480)
        )
        let docsBuilding = Deployment(
            id: PreviewData.buildingDeploymentID, projectId: "prj_docs", projectName: "docs-portal",
            state: .building, branch: "feat/previews", createdAt: now.addingTimeInterval(-95),
            url: PreviewData.url("https://vercel.com/lucasstop/docs-portal/building"),
            buildingAt: now.addingTimeInterval(-85), readyAt: nil
        )
        let apiFailed = Deployment(
            id: "dpl_preview_failed", projectId: "prj_api", projectName: "checkout-api",
            state: .error, branch: "fix/webhook-retry", createdAt: now.addingTimeInterval(-420),
            url: PreviewData.url("https://vercel.com/lucasstop/checkout-api/failed"),
            buildingAt: now.addingTimeInterval(-410), readyAt: now.addingTimeInterval(-340)
        )
        let webReady = Deployment(
            id: "dpl_preview_ready", projectId: "prj_web", projectName: "web-app",
            state: .ready, branch: "main", createdAt: now.addingTimeInterval(-900),
            url: PreviewData.url("https://vercel.com/lucasstop/web-app/ready"),
            buildingAt: now.addingTimeInterval(-890), readyAt: now.addingTimeInterval(-780)
        )
        return ["prj_web": [webReady], "prj_api": [apiFailed], "prj_docs": [docsBuilding, docsPrevious]]
    }

    static func empty() -> PreviewVercelClient {
        PreviewVercelClient(
            teams: [], projects: [VercelProject(id: "prj_web", name: "web-app")],
            deploymentsByProject: [:], buildEventsByDeployment: [:], login: "lucasstop", error: nil
        )
    }

    static func failing(_ error: any Error) -> PreviewVercelClient {
        PreviewVercelClient(
            teams: [], projects: [], deploymentsByProject: [:],
            buildEventsByDeployment: [:], login: "lucasstop", error: error
        )
    }
}
#endif

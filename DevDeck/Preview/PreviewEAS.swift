#if DEBUG
import Foundation

struct PreviewEASClient: EASClientProtocol {
    var failure: (any Error)?
    var isEmpty = false

    static let project = EASProject(id: "app_1", name: "Meu App", slug: "meu-app", account: "acme")

    func fetchLogin(token: String) async throws -> String { "acme" }

    func fetchProjects(token: String) async throws -> [EASProject] {
        if let failure { throw failure }
        return [Self.project]
    }

    func fetchBuilds(project: EASProject, token: String, limit: Int) async throws -> [EASBuild] {
        if isEmpty { return [] }
        return [
            EASBuild(id: "b1", project: project, profile: "production", platform: "IOS", state: .errored,
                     branch: "main", createdAt: .now.addingTimeInterval(-120)),
            EASBuild(id: "b2", project: project, profile: "preview", platform: "ANDROID", state: .inProgress,
                     branch: "dev", createdAt: .now.addingTimeInterval(-480))
        ]
    }
}

extension PreviewData {
    static let easAccount = Account(id: UUID(), service: .eas, label: "Pessoal", login: "acme")

    /// Uma conta da Expo com o projeto marcado.
    static func makeEASStore(_ client: PreviewEASClient = PreviewEASClient()) -> StatusStore {
        let account = easAccount
        let keychain = PreviewKeychainStore()
        try? keychain.save("preview-eas-token", for: account.keychainAccount)
        let settings = makeSettingsStore { store in
            store.accounts = [account]
            store.setSelection(AccountSelection(projectIds: [PreviewEASClient.project.id]), for: account.id)
        }
        let store = StatusStore(
            keychain: keychain,
            vercel: PreviewVercelClient.empty(),
            github: PreviewGitHubClient.empty(),
            settings: settings,
            eas: client
        )
        Task { await store.refresh() }
        return store
    }
}
#endif

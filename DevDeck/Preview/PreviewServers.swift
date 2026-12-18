#if DEBUG
import Foundation

struct PreviewHealthChecker: HTTPHealthChecking {
    func check(_ url: URL) async -> HTTPHealth {
        url.host() == "falha.exemplo.com.br" ? .down(reason: "HTTP 503") : .up(code: 200, milliseconds: 180)
    }
}

struct PreviewSFTPChecker: SFTPHealthChecking {
    func check(_ settings: SFTPSettings, secret: String, knownHostKey: String?) async -> SFTPHealth {
        .authRefused
    }
}

extension PreviewData {
    static let servers = [
        Server(id: UUID(), name: "Site", httpURL: "https://exemplo.com.br"),
        Server(id: UUID(), name: "API", httpURL: "https://falha.exemplo.com.br")
    ]

    static var serverSamples: [ServerSample] {
        [185, 178, 190, 182, 520, 900, 430, 200, 186, 179].enumerated().map { index, value in
            ServerSample(date: .now.addingTimeInterval(Double(index - 10) * 3_600), milliseconds: value)
        }
    }

    static func makeServerStore() -> StatusStore {
        let store = StatusStore(
            keychain: PreviewKeychainStore(),
            vercel: PreviewVercelClient.empty(),
            github: PreviewGitHubClient.empty(),
            settings: makeSettingsStore { $0.servers = servers },
            healthChecker: PreviewHealthChecker(),
            sftpChecker: PreviewSFTPChecker()
        )
        Task { await store.refresh() }
        return store
    }
}
#endif

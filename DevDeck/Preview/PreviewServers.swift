#if DEBUG
import Foundation

struct PreviewHealthChecker: HTTPHealthChecking {
    func check(_ url: URL) async -> HTTPHealth {
        url.host() == "falha.exemplo.com.br" ? .down(reason: "HTTP 503") : .up(code: 200, milliseconds: 180)
    }
}

struct PreviewSFTPChecker: SFTPHealthChecking {
    func check(_ settings: SSHEndpoint, secret: String, knownHostKey: String?) async -> SFTPHealth {
        .authRefused
    }
}

struct PreviewSSHRunner: SSHCommandRunning {
    func run(
        _ commands: [String],
        on endpoint: SSHEndpoint,
        secret: String,
        knownHostKey: String?
    ) async -> Result<SSHOutput, SSHFailure> {
        .failure(.failed(reason: "sem resposta"))
    }
}

extension PreviewData {
    static let metrics = ServerMetrics(outputs: [
        "2.08 1.10 0.90 1/300 999", "8", "MemTotal: 11219712 kB\nMemAvailable: 10066329 kB", "3060.0 0.0",
        "Filesystem 1024-blocks Used Available Capacity Mounted\n/dev/sdd 1055762868 24117248 1 3% /",
        "45, 0", ""
    ])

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
            sftpChecker: PreviewSFTPChecker(),
            sshRunner: PreviewSSHRunner()
        )
        Task { await store.refresh() }
        return store
    }
}
#endif

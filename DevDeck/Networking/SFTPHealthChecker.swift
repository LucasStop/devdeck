import Citadel
import Foundation

protocol SFTPHealthChecking: Sendable {
    /// Entra, abre o SFTP e resolve o diretório inicial. `knownHostKey` nil aceita e devolve a chave.
    func check(_ settings: SSHEndpoint, secret: String, knownHostKey: String?) async -> SFTPHealth
}

struct SFTPHealthChecker: SFTPHealthChecking {
    var timeout: Duration = .seconds(10)

    func check(_ settings: SSHEndpoint, secret: String, knownHostKey: String?) async -> SFTPHealth {
        let result = await SSHSession.run(
            settings,
            secret: secret,
            knownHostKey: knownHostKey,
            timeout: timeout
        ) { client in
            let sftp = try await client.openSFTP()
            _ = try await sftp.getRealPath(atPath: ".")
        }
        switch result {
        case let .success(success): return .connected(hostKey: success.hostKey)
        case .failure(.authRefused): return .authRefused
        case .failure(.hostKeyChanged): return .hostKeyChanged
        case let .failure(.failed(reason)): return .failed(reason: reason)
        }
    }
}

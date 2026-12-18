import Citadel
import Crypto
import Foundation
import NIOCore
import NIOSSH
import os

protocol SFTPHealthChecking: Sendable {
    /// Entra, abre o SFTP e resolve o diretório inicial. `knownHostKey` nil aceita e devolve a chave.
    func check(_ settings: SFTPSettings, secret: String, knownHostKey: String?) async -> SFTPHealth
}

enum SSHSecret {
    private static let begin = "-----BEGIN OPENSSH PRIVATE KEY-----"
    private static let end = "-----END OPENSSH PRIVATE KEY-----"

    static func isPrivateKey(_ secret: String) -> Bool {
        secret.contains("PRIVATE KEY-----")
    }

    /// Refaz as quebras de linha: o campo de senha pode trocá-las por espaço ou removê-las.
    static func normalizedKey(_ secret: String) -> String {
        let body = secret
            .replacingOccurrences(of: begin, with: "")
            .replacingOccurrences(of: end, with: "")
            .filter { !$0.isWhitespace }
        let lines = stride(from: 0, to: body.count, by: 70).map { offset in
            String(body.dropFirst(offset).prefix(70))
        }
        return ([begin] + lines + [end]).joined(separator: "\n") + "\n"
    }
}

struct SFTPHealthChecker: SFTPHealthChecking {
    var timeout: Duration = .seconds(10)

    func check(_ settings: SFTPSettings, secret: String, knownHostKey: String?) async -> SFTPHealth {
        let method: @Sendable () -> SSHAuthenticationMethod
        if SSHSecret.isPrivateKey(secret) {
            let text = SSHSecret.normalizedKey(secret)
            // Só ed25519 sem passphrase.
            guard (try? Curve25519.Signing.PrivateKey(sshEd25519: text)) != nil else {
                return .failed(reason: "chave não suportada (use ed25519 sem passphrase)")
            }
            method = {
                let key = (try? Curve25519.Signing.PrivateKey(sshEd25519: text)) ?? Curve25519.Signing.PrivateKey()
                return .ed25519(username: settings.user, privateKey: key)
            }
        } else {
            method = { .passwordBased(username: settings.user, password: secret) }
        }
        return await Self.race(timeout: timeout) {
            await Self.connect(settings, method: method, knownHostKey: knownHostKey)
        }
    }

    private static func connect(
        _ settings: SFTPSettings,
        method: @Sendable () -> SSHAuthenticationMethod,
        knownHostKey: String?
    ) async -> SFTPHealth {
        let pin = HostKeyPin(expected: knownHostKey)
        do {
            let client = try await SSHClient.connect(
                host: settings.host,
                port: settings.port,
                authenticationMethod: method(),
                hostKeyValidator: .custom(pin),
                reconnect: .never
            )
            do {
                let sftp = try await client.openSFTP()
                _ = try await sftp.getRealPath(atPath: ".")
                try? await client.close()
                return .connected(hostKey: pin.seen)
            } catch {
                try? await client.close()
                return .failed(reason: "SFTP indisponível")
            }
        } catch {
            if pin.rejected { return .hostKeyChanged }
            if case SSHClientError.allAuthenticationOptionsFailed = error { return .authRefused }
            return .failed(reason: "sem resposta")
        }
    }

    /// A conexão não obedece a cancelamento: quem chegar primeiro responde, e a conexão atrasada se fecha sozinha.
    static func race(timeout: Duration, _ operation: @escaping @Sendable () async -> SFTPHealth) async -> SFTPHealth {
        let answered = OSAllocatedUnfairLock(initialState: false)
        return await withCheckedContinuation { continuation in
            @Sendable func answer(_ value: SFTPHealth) {
                let first = answered.withLock { done in
                    defer { done = true }
                    return !done
                }
                if first { continuation.resume(returning: value) }
            }
            Task { answer(await operation()) }
            Task {
                try? await Task.sleep(for: timeout)
                answer(.failed(reason: "tempo esgotado"))
            }
        }
    }
}

private final class HostKeyPin: NIOSSHClientServerAuthenticationDelegate, Sendable {
    private struct State {
        var seen = ""
        var rejected = false
    }

    private struct Changed: Error {}

    private let expected: String?
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(expected: String?) {
        self.expected = expected
    }

    var seen: String { state.withLock { $0.seen } }
    var rejected: Bool { state.withLock { $0.rejected } }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let key = String(openSSHPublicKey: hostKey)
        let matches = expected == nil || expected == key
        state.withLock {
            $0.seen = key
            $0.rejected = !matches
        }
        if matches {
            validationCompletePromise.succeed(())
        } else {
            validationCompletePromise.fail(Changed())
        }
    }
}

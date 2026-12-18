import Citadel
import Crypto
import Foundation
import NIOCore
import NIOSSH
import os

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

/// Conexão comum ao SFTP e aos comandos: autentica, confere a chave fixada, roda e fecha.
enum SSHSession {
    static func run<Value: Sendable>(
        _ endpoint: SSHEndpoint,
        secret: String,
        knownHostKey: String?,
        timeout: Duration,
        body: @escaping @Sendable (SSHClient) async throws -> Value
    ) async -> Result<(value: Value, hostKey: String), SSHFailure> {
        var key: Curve25519.Signing.PrivateKey?
        if SSHSecret.isPrivateKey(secret) {
            // Só ed25519 sem passphrase.
            key = try? Curve25519.Signing.PrivateKey(sshEd25519: SSHSecret.normalizedKey(secret))
            let unsupported = SSHFailure.failed(reason: "chave não suportada (use ed25519 sem passphrase)")
            guard key != nil else { return .failure(unsupported) }
        }
        let raw = key?.rawRepresentation
        return await race(timeout: timeout) {
            let method: SSHAuthenticationMethod
            if let raw, let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
                method = .ed25519(username: endpoint.user, privateKey: key)
            } else {
                method = .passwordBased(username: endpoint.user, password: secret)
            }
            let pin = HostKeyPin(expected: knownHostKey)
            do {
                let client = try await SSHClient.connect(
                    host: endpoint.host,
                    port: endpoint.port,
                    authenticationMethod: method,
                    hostKeyValidator: .custom(pin),
                    reconnect: .never
                )
                do {
                    let value = try await body(client)
                    try? await client.close()
                    return .success((value, pin.seen))
                } catch {
                    try? await client.close()
                    return .failure(.failed(reason: "serviço indisponível"))
                }
            } catch {
                if pin.rejected { return .failure(.hostKeyChanged) }
                if case SSHClientError.allAuthenticationOptionsFailed = error { return .failure(.authRefused) }
                return .failure(.failed(reason: "sem resposta"))
            }
        }
    }

    /// A conexão não obedece a cancelamento: quem chegar primeiro responde, e a conexão atrasada se fecha sozinha.
    static func race<Value: Sendable>(
        timeout: Duration,
        _ operation: @escaping @Sendable () async -> Result<Value, SSHFailure>
    ) async -> Result<Value, SSHFailure> {
        let answered = OSAllocatedUnfairLock(initialState: false)
        return await withCheckedContinuation { continuation in
            @Sendable func answer(_ value: Result<Value, SSHFailure>) {
                let first = answered.withLock { done in
                    defer { done = true }
                    return !done
                }
                if first { continuation.resume(returning: value) }
            }
            Task { answer(await operation()) }
            Task {
                try? await Task.sleep(for: timeout)
                answer(.failure(.failed(reason: "tempo esgotado")))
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

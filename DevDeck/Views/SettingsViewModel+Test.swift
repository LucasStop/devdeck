import Foundation

/// Resultado do "Testar conexão" (D12 v4).
enum ConnectionTest: Equatable, Sendable {
    case testing
    case succeeded(String)
    case failed(String)
}

/// Testa o rascunho do servidor selecionado sem salvar nada, nem fixar chave de host.
extension SettingsViewModel {
    var selectedConnectionTest: ConnectionTest? {
        selectedServer.flatMap { connectionTests[$0.id] }
    }

    func testSelectedConnection() async {
        guard let server = selectedServer else { return }
        if let message = error(in: server) {
            connectionTests[server.id] = .failed(message)
            return
        }
        connectionTests[server.id] = .testing
        let result = await run(server)
        // Campo editado durante o teste apaga o estado: o resultado antigo não volta.
        guard connectionTests[server.id] == .testing else { return }
        connectionTests[server.id] = result
    }

    /// HTTP, SFTP e SSH na ordem; a primeira falha encerra.
    private func run(_ server: Server) async -> ConnectionTest {
        var passed: [String] = []
        for check in [testHTTP, testSFTP, testSSH] {
            switch await check(server) {
            case let .succeeded(message): passed.append(message)
            case let .failed(message): return .failed(message)
            case .testing, nil: continue
            }
        }
        return .succeeded(passed.joined(separator: " · "))
    }

    private func testHTTP(_ server: Server) async -> ConnectionTest? {
        guard server.usesHTTP, let url = server.checkURL else { return nil }
        switch await healthChecker.check(url) {
        case let .up(code, milliseconds): return .succeeded("HTTP \(code) em \(milliseconds) ms")
        case let .down(reason): return .failed("HTTP: \(reason)")
        }
    }

    private func testSFTP(_ server: Server) async -> ConnectionTest? {
        guard let sftp = server.sftp else { return nil }
        guard let secret = secret(drafts: serverSecretDrafts, account: .sftp(server.id), id: server.id)
        else { return .failed("SFTP: falta a senha ou chave") }
        let pinned = settings.hostKey(for: server.id, target: sftp)
        switch await sftpChecker.check(sftp, secret: secret, knownHostKey: pinned) {
        case .connected: return .succeeded("SFTP conectado")
        case .authRefused: return .failed(Self.message(for: .authRefused))
        case .hostKeyChanged: return .failed(Self.message(for: .hostKeyChanged))
        case let .failed(reason): return .failed("SFTP: \(reason)")
        }
    }

    private func testSSH(_ server: Server) async -> ConnectionTest? {
        guard let ssh = server.ssh else { return nil }
        guard let secret = secret(drafts: sshSecretDrafts, account: .ssh(server.id), id: server.id)
        else { return .failed("SSH: falta a chave") }
        let prefix = ssh.commandPrefix.trimmingCharacters(in: .whitespaces)
        let command = ServerMetrics.servicesCommand(pattern: ssh.servicePattern)
        let commands = ssh.servicePattern.isEmpty ? [] : [prefix.isEmpty ? command : "\(prefix) \(command)"]
        let pinned = settings.hostKey(for: server.id, target: ssh.endpoint)
        switch await sshRunner.run(commands, on: ssh.endpoint, secret: secret, knownHostKey: pinned) {
        case let .failure(failure):
            return .failed(Self.message(for: failure))
        case let .success(output):
            let connected = "SSH conectado em \(output.milliseconds) ms"
            guard let first = output.outputs.first else { return .succeeded(connected) }
            guard let text = first else { return .failed("SSH: serviços ilegíveis") }
            return .succeeded("\(connected) · serviços encontrados: \(ServerMetrics.services(in: text).count)")
        }
    }

    private func secret(drafts: [UUID: String], account: KeychainAccount, id: UUID) -> String? {
        if let draft = drafts[id], !draft.isEmpty { return draft }
        return try? keychain.read(for: account)
    }

    private static func message(for failure: SSHFailure) -> String {
        switch failure {
        case .authRefused: "Chave recusada: confira usuário e chave"
        case .hostKeyChanged: "A chave do servidor mudou"
        case let .failed(reason): "SSH: \(reason)"
        }
    }
}

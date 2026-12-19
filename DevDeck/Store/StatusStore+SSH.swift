import Foundation

enum ServerMetricsState: Equatable, Sendable {
    case loading
    case loaded(ServerMetrics, readAt: Date)
    case unavailable
}

/// Última tentativa de SSH de um servidor.
struct SSHAttempt: Sendable {
    let settings: SSHSettings
    let secret: String
    let health: SSHHealth
    let date: Date

    var isRefused: Bool { health == .down(.authRefused) }
}

extension StatusStore {
    /// Só conecta a cada ciclo em servidor só SSH ou com serviço vigiado.
    func checkSSH(_ server: Server, window: TimeInterval, now: Date) async -> SSHHealth? {
        guard let settings = server.ssh else { return nil }
        let onlySSH = !server.usesHTTP && server.sftp == nil
        guard onlySSH || !settings.servicePattern.isEmpty else { return nil }
        guard let secret = try? keychain.read(for: .ssh(server.id)) else {
            return .down(.failed(reason: "sem senha ou chave"))
        }
        if let last = sshAttempts[server.id], last.settings == settings, last.secret == secret,
           now.timeIntervalSince(last.date) < (last.isRefused ? SFTPAttempt.suspension : window) {
            return last.health
        }
        let commands = settings.servicePattern.isEmpty
            ? [] : [ServerMetrics.servicesCommand(pattern: settings.servicePattern)]
        let health: SSHHealth
        switch await runSSH(commands, server: server, settings: settings, secret: secret) {
        case let .success(output):
            if let first = output.outputs.first, first == nil {
                health = .down(.failed(reason: "serviços ilegíveis"))
            } else {
                let services = output.outputs.first.flatMap { $0 }.map(ServerMetrics.services) ?? []
                health = .reachable(milliseconds: output.milliseconds, services: services)
            }
        case let .failure(failure):
            health = .down(failure)
        }
        sshAttempts[server.id] = SSHAttempt(settings: settings, secret: secret, health: health, date: now)
        return health
    }

    /// Métricas só de servidor aberto (linha expandida ou fixado). Falha vira "métricas indisponíveis",
    /// sem mexer no ícone.
    func loadMetrics(now: Date = Date(), includePinned: Bool = false) async {
        var ids = includePinned ? pinnedServers : []
        if case let .server(id)? = expansion.expanded { ids.insert(id) }
        // ponytail: um SSH por vez; paralelizar se os fixados deixarem a atualização lenta.
        for id in ids { await loadMetrics(of: id, now: now) }
    }

    private func loadMetrics(of id: UUID, now: Date) async {
        guard let server = settings.servers.first(where: { $0.id == id }),
              let ssh = server.ssh, ssh.readsMetrics else { return }
        guard let secret = try? keychain.read(for: .ssh(id)) else {
            serverMetrics[id] = .unavailable
            return
        }
        if let last = sshAttempts[id], last.isRefused, last.settings == ssh, last.secret == secret,
           now.timeIntervalSince(last.date) < SFTPAttempt.suspension {
            serverMetrics[id] = .unavailable
            return
        }
        // O popover atualiza a cada poucos segundos: não reconecta por métrica recente.
        if case let .loaded(_, readAt)? = serverMetrics[id], now.timeIntervalSince(readAt) < 30 { return }
        if serverMetrics[id] == nil { serverMetrics[id] = .loading }
        switch await runSSH(ServerMetrics.commands, server: server, settings: ssh, secret: secret) {
        case let .success(output):
            serverMetrics[id] = ServerMetrics(outputs: output.outputs).map { .loaded($0, readAt: now) } ?? .unavailable
        case let .failure(failure):
            serverMetrics[id] = .unavailable
            if failure == .authRefused {
                sshAttempts[id] = SSHAttempt(settings: ssh, secret: secret, health: .down(failure), date: now)
            }
        }
    }

    private func runSSH(
        _ commands: [String],
        server: Server,
        settings ssh: SSHSettings,
        secret: String
    ) async -> Result<SSHOutput, SSHFailure> {
        let prefix = ssh.commandPrefix.trimmingCharacters(in: .whitespaces)
        let prefixed = prefix.isEmpty ? commands : commands.map { "\(prefix) \($0)" }
        let pinned = settings.hostKey(for: server.id, target: ssh.endpoint)
        let result = await sshRunner.run(prefixed, on: ssh.endpoint, secret: secret, knownHostKey: pinned)
        if pinned == nil, case let .success(output) = result {
            settings.setHostKey(output.hostKey, for: server.id, target: ssh.endpoint)
        }
        return result
    }
}

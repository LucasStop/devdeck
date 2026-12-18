import Foundation

/// Última tentativa de SFTP de um servidor, para não repetir login à toa.
struct SFTPAttempt: Sendable {
    /// Recusa de autenticação suspende as tentativas (fail2ban), até isso passar ou os Ajustes mudarem.
    static let suspension: TimeInterval = 900

    let settings: SSHEndpoint
    let secret: String
    let health: SFTPHealth
    let date: Date

    func stillValid(for settings: SSHEndpoint, secret: String, window: TimeInterval, now: Date) -> Bool {
        guard self.settings == settings, self.secret == secret else { return false }
        let age = now.timeIntervalSince(date)
        return age < (health == .authRefused ? Self.suspension : window)
    }
}

/// Checagem dos servidores (aba Servidores, US-09).
extension StatusStore {
    var hasServers: Bool { !settings.servers.isEmpty }

    /// Todos em paralelo, na ordem dos Ajustes. Cada ciclo vira uma amostra no histórico.
    /// `window`: no refresh rápido do popover, reaproveita o SFTP mais recente que isso.
    func checkServers(reusingWithin window: TimeInterval = 0, now: Date = Date()) async -> [ServerStatus] {
        let configured = settings.servers
        let results = await withTaskGroup(of: (Int, ServerStatus).self) { group in
            for (index, server) in configured.enumerated() {
                group.addTask {
                    async let http = self.checkHTTP(server)
                    async let sftp = self.checkSFTP(server, window: window, now: now)
                    async let ssh = self.checkSSH(server, window: window, now: now)
                    let status = ServerStatus(server: server, http: await http, sftp: await sftp, ssh: await ssh)
                    return (index, status)
                }
            }
            var all: [(Int, ServerStatus)] = []
            for await result in group {
                all.append(result)
            }
            return all.sorted { $0.0 < $1.0 }.map(\.1)
        }
        history.record(
            Dictionary(uniqueKeysWithValues: results.compactMap { status in
                status.http.map { (status.id, ServerSample(date: now, milliseconds: $0.milliseconds)) }
            }),
            now: now
        )
        return results
    }

    private func checkHTTP(_ server: Server) async -> HTTPHealth? {
        guard server.usesHTTP else { return nil }
        guard let url = server.checkURL else { return .down(reason: "URL inválida") }
        return await healthChecker.check(url)
    }

    private func checkSFTP(_ server: Server, window: TimeInterval, now: Date) async -> SFTPHealth? {
        guard let target = server.sftp else { return nil }
        guard let secret = try? keychain.read(for: .sftp(server.id)) else {
            return .failed(reason: "sem senha ou chave")
        }
        if let last = sftpAttempts[server.id], last.stillValid(for: target, secret: secret, window: window, now: now) {
            return last.health
        }
        let pinned = settings.hostKey(for: server.id, target: target)
        let health = await sftpChecker.check(target, secret: secret, knownHostKey: pinned)
        if pinned == nil, case let .connected(hostKey) = health {
            settings.setHostKey(hostKey, for: server.id, target: target)
        }
        sftpAttempts[server.id] = SFTPAttempt(settings: target, secret: secret, health: health, date: now)
        return health
    }
}

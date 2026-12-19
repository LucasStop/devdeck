import Foundation

struct ServerRow: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let detail: String
    let isUp: Bool
    let samples: [ServerSample]
    var showsChart = true
    var servicesTitle = ""
    var hasStoppedService = false
    var servicesLine = ""
    var metrics: ServerMetricsState?
    var uptimePrefix = ""
    var isPinned = false
    var sshCommand: String?
    var logsCommand: String?
}

extension PopoverViewModel {
    /// Contador da aba: servidores fora do ar.
    var failingServerCount: Int { store.servers.filter { !$0.isUp }.count }

    func serverSection(matching query: String) -> SourceSection<ServerRow> {
        if !store.hasServers { return .notConfigured }
        if store.servers.isEmpty { return .loading }
        let ordered = store.servers.map { ($0.isUp ? RowState.ok : .failed, $0) }.sorted { $0.0 < $1.0 }
        return Self.section(alerts(ordered, \.0).map { serverRow($0.1) }, query: query, fields: { [$0.title] })
    }

    func copy(_ text: String) {
        opener.copy(text)
    }

    func runInTerminal(_ command: String) {
        opener.runInTerminal(command)
    }

    func togglePin(_ id: UUID) async {
        await store.togglePin(id)
    }

    private func serverRow(_ status: ServerStatus) -> ServerRow {
        ServerRow(
            id: status.id,
            title: "\(status.server.name) — \(ServerPresentation.state(status))",
            detail: ServerPresentation.detail(status),
            isUp: status.isUp,
            samples: store.history.samples(for: status.id),
            showsChart: status.http != nil,
            servicesTitle: ServerPresentation.servicesTitle(status),
            hasStoppedService: ServerPresentation.hasStoppedService(status),
            servicesLine: ServerPresentation.servicesLine(status, metrics: store.serverMetrics[status.id]),
            metrics: status.server.ssh?.readsMetrics == true ? store.serverMetrics[status.id] ?? .loading : nil,
            uptimePrefix: status.server.ssh?.commandPrefix.contains("wsl") == true ? "WSL ligado há" : "Ligado há",
            isPinned: store.pinnedServers.contains(status.id),
            sshCommand: status.server.ssh.flatMap(ServerPresentation.sshCommand),
            logsCommand: status.server.ssh.flatMap(ServerPresentation.logsCommand)
        )
    }
}

enum ServerPresentation {
    /// nil com usuário ou host fora de `[A-Za-z0-9._:-]`: o texto vai para um shell.
    static func sshCommand(_ ssh: SSHSettings) -> String? {
        let allowed = { (text: String) in
            !text.isEmpty && !text.hasPrefix("-")
                && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._:-".contains($0)) }
        }
        guard allowed(ssh.endpoint.user), allowed(ssh.endpoint.host) else { return nil }
        let port = ssh.endpoint.port == 22 ? "" : "-p \(ssh.endpoint.port) "
        return "ssh \(port)\(ssh.endpoint.user)@\(ssh.endpoint.host)"
    }

    /// Só com serviço vigiado.
    static func logsCommand(_ ssh: SSHSettings) -> String? {
        guard !ssh.servicePattern.isEmpty, ssh.hasValidPattern, let base = sshCommand(ssh) else { return nil }
        let prefix = ssh.commandPrefix.trimmingCharacters(in: .whitespaces)
        let remote = (prefix.isEmpty ? "" : prefix + " ") + "journalctl -u '\(ssh.servicePattern)' -n 200 --no-pager"
        return "\(base) " + shellQuoted(remote)
    }

    private static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func state(_ status: ServerStatus) -> String {
        if status.isUp { return "no ar" }
        return status.http?.isUp == true && status.sftp?.isUp == false ? "SFTP falhou" : "falhou"
    }

    static func detail(_ status: ServerStatus) -> String {
        let http: String? = status.http.map { health in
            switch health {
            case let .up(code, milliseconds): "HTTP \(code), \(milliseconds) ms"
            case let .down(reason): reason.hasPrefix("HTTP ") ? reason : "HTTP: \(reason)"
            }
        }
        return ([http, status.sftp?.label] + sshDetail(status)).compactMap { $0 }.joined(separator: " · ")
    }

    private static func sshDetail(_ status: ServerStatus) -> [String?] {
        switch status.ssh {
        case nil:
            return []
        case let .down(failure):
            return ["SSH: \(failure.label)"]
        case let .reachable(milliseconds, services):
            let host = status.server.ssh?.endpoint.host ?? ""
            let link = "\(isTailscale(host) ? "Tailscale" : "SSH") \(milliseconds) ms"
            guard status.server.ssh?.servicePattern.isEmpty == false else { return [link] }
            guard !services.isEmpty else { return [link, "nenhum serviço encontrado"] }
            let active = services.filter(\.isActive).count
            return [link, "\(active) de \(services.count) \(noun(services)) ativos"]
        }
    }

    /// Endereço da VPN: nome `.ts.net` ou faixa 100.64.0.0/10.
    static func isTailscale(_ host: String) -> Bool {
        if host.hasSuffix(".ts.net") { return true }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
    }

    private static func noun(_ services: [ServiceState]) -> String {
        services.allSatisfy { $0.unit.hasPrefix("actions.runner.") } ? "runners" : "serviços"
    }

    static func servicesTitle(_ status: ServerStatus) -> String {
        guard case let .reachable(_, services) = status.ssh, !services.isEmpty else { return "" }
        return noun(services) == "runners" ? "Runners de CI" : "Serviços"
    }

    static func hasStoppedService(_ status: ServerStatus) -> Bool {
        guard case let .reachable(_, services) = status.ssh else { return false }
        return services.contains { !$0.isActive }
    }

    static func servicesLine(_ status: ServerStatus, metrics: ServerMetricsState?) -> String {
        guard case let .reachable(_, services) = status.ssh, !services.isEmpty else { return "" }
        var parts = services.map { service in
            let name = service.unit.dropLast(".service".count).split(separator: ".").last.map(String.init)
            return "\(name ?? service.unit) \(service.isActive ? "ativo" : "parado")"
        }
        if case let .loaded(values, _) = metrics, let failed = values.failedServices {
            parts.append(failed == 0 ? "nenhum serviço com falha" : "\(failed) com falha")
        }
        return parts.joined(separator: " · ")
    }

    static func summary(_ samples: [ServerSample]) -> String {
        guard let stats = ServerStats(samples: samples) else { return "Sem resposta nas últimas 24 h." }
        let availability = stats.availability.formatted(
            .number.precision(.fractionLength(0...1)).locale(Locale(identifier: "pt_BR"))
        )
        return "mín. \(stats.minimum) ms · média \(stats.average) ms · máx. \(stats.maximum) ms"
            + " · disponibilidade \(availability)%"
    }
}

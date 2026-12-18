import Foundation

struct ServerRow: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let detail: String
    let isUp: Bool
    let samples: [ServerSample]
    var showsChart = true
    var timeLabel = ""
}

extension PopoverViewModel {
    /// Contador da aba: servidores fora do ar.
    var failingServerCount: Int { store.servers.filter { !$0.isUp }.count }

    func serverSection(matching query: String) -> SourceSection<ServerRow> {
        if !store.hasServers { return .notConfigured }
        if store.servers.isEmpty { return .loading }
        return Self.section(store.servers.map(serverRow), query: query, fields: { [$0.title] })
    }

    private func serverRow(_ status: ServerStatus) -> ServerRow {
        ServerRow(
            id: status.id,
            title: "\(status.server.name) — \(ServerPresentation.state(status))",
            detail: ServerPresentation.detail(status),
            isUp: status.isUp,
            samples: store.history.samples(for: status.id),
            showsChart: status.http != nil,
            timeLabel: store.lastRefreshAt.map { RelativeTime.label(since: $0, now: now) } ?? ""
        )
    }
}

enum ServerPresentation {
    static func state(_ status: ServerStatus) -> String {
        if status.isUp { return "no ar" }
        return status.http?.isUp == true ? "SFTP falhou" : "falhou"
    }

    static func detail(_ status: ServerStatus) -> String {
        let http: String? = status.http.map { health in
            switch health {
            case let .up(code, milliseconds): "HTTP \(code), \(milliseconds) ms"
            case let .down(reason): reason.hasPrefix("HTTP ") ? reason : "HTTP: \(reason)"
            }
        }
        return [http, status.sftp?.label].compactMap { $0 }.joined(separator: " · ")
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

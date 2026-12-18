import Foundation

/// Checagem dos servidores (aba Servidores, US-09).
extension StatusStore {
    var hasServers: Bool { !settings.servers.isEmpty }

    /// Todos em paralelo, na ordem dos Ajustes. Cada ciclo vira uma amostra no histórico.
    func checkServers() async -> [ServerStatus] {
        let checker = healthChecker
        let configured = settings.servers
        let results = await withTaskGroup(of: (Int, ServerStatus).self) { group in
            for (index, server) in configured.enumerated() {
                group.addTask {
                    let health: HTTPHealth = if let url = server.checkURL {
                        await checker.check(url)
                    } else {
                        .down(reason: "URL inválida")
                    }
                    return (index, ServerStatus(server: server, health: health))
                }
            }
            var all: [(Int, ServerStatus)] = []
            for await result in group {
                all.append(result)
            }
            return all.sorted { $0.0 < $1.0 }.map(\.1)
        }
        let now = Date()
        history.record(
            Dictionary(uniqueKeysWithValues: results.map {
                ($0.id, ServerSample(date: now, milliseconds: $0.health.milliseconds))
            }),
            now: now
        )
        return results
    }
}

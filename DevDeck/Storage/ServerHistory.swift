import Foundation

/// Amostras das últimas 24 h por servidor. Com `fileURL` nil fica só em memória (testes e previews).
/// Não guarda segredo: só horário e tempo de resposta.
@MainActor
final class ServerHistory {
    static let retention: TimeInterval = 86_400

    private var stored: [String: [ServerSample]] = [:]
    private let fileURL: URL?

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL
        if let fileURL, let data = try? Data(contentsOf: fileURL) {
            stored = (try? JSONDecoder().decode([String: [ServerSample]].self, from: data)) ?? [:]
        }
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory.appending(path: "DevDeck/server-history.json")
    }

    func samples(for id: UUID) -> [ServerSample] {
        stored[id.uuidString] ?? []
    }

    /// Junta as amostras do ciclo, descarta o que passou de 24 h e servidores que saíram dos Ajustes.
    func record(_ samples: [UUID: ServerSample], now: Date) {
        var updated: [String: [ServerSample]] = [:]
        for (id, sample) in samples {
            updated[id.uuidString] = (self.samples(for: id) + [sample])
                .filter { now.timeIntervalSince($0.date) <= Self.retention }
        }
        stored = updated
        save()
    }

    // ponytail: regrava o arquivo inteiro a cada ciclo; com poucos servidores são centenas de KB.
    private func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(stored) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }
}

import Foundation

/// Leitura das saídas dos comandos. Campo ausente ou ilegível fica nil.
struct ServerMetrics: Equatable, Sendable {
    var load: Double?
    var cpus: Int?
    var memoryUsedKB: Int?
    var memoryTotalKB: Int?
    var diskUsedKB: Int?
    var diskTotalKB: Int?
    var uptimeSeconds: Double?
    var gpuTemperature: Int?
    var gpuUsage: Int?
    var failedServices: Int?

    static let commands = [
        "cat /proc/loadavg",
        "nproc",
        "cat /proc/meminfo",
        "cat /proc/uptime",
        "df -P /",
        "nvidia-smi --query-gpu=temperature.gpu,utilization.gpu --format=csv,noheader,nounits",
        "systemctl list-units --failed --type=service --plain --no-legend"
    ]

    /// nil quando nada veio.
    init?(outputs: [String?]) {
        guard outputs.count == Self.commands.count, outputs.contains(where: { $0 != nil }) else { return nil }
        load = outputs[0].flatMap { Double(Self.fields($0).first ?? "") }
        cpus = outputs[1].flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let memory = outputs[2] {
            let total = Self.kilobytes("MemTotal:", in: memory)
            memoryTotalKB = total
            if let total, let available = Self.kilobytes("MemAvailable:", in: memory) {
                memoryUsedKB = total - available
            }
        }
        uptimeSeconds = outputs[3].flatMap { Double(Self.fields($0).first ?? "") }
        if let line = outputs[4]?.split(whereSeparator: \.isNewline).dropFirst().first {
            let columns = Self.fields(String(line))
            if columns.count >= 3 {
                diskTotalKB = Int(columns[1])
                diskUsedKB = Int(columns[2])
            }
        }
        if let line = outputs[5]?.split(whereSeparator: \.isNewline).first {
            let columns = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if columns.count == 2 {
                // Alguns drivers respondem com casas decimais ("44.40").
                gpuTemperature = Double(columns[0]).map { Int($0.rounded()) }
                gpuUsage = Double(columns[1]).map { Int($0.rounded()) }
            }
        }
        failedServices = outputs[6].map { Self.services(in: $0).count }
    }

    static func servicesCommand(pattern: String) -> String {
        "systemctl list-units --all --type=service --plain --no-legend \"\(pattern)\""
    }

    /// Colunas do `systemctl`: unidade, carga, ativo, subestado, descrição.
    static func services(in output: String) -> [ServiceState] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let columns = fields(String(line))
            guard columns.count >= 4, columns[0].hasSuffix(".service") else { return nil }
            return ServiceState(unit: columns[0], isActive: columns[2] == "active")
        }
    }

    private static func fields(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static func kilobytes(_ key: String, in text: String) -> Int? {
        text.split(whereSeparator: \.isNewline)
            .first { $0.hasPrefix(key) }
            .flatMap { Int(fields(String($0)).dropFirst().first ?? "") }
    }
}

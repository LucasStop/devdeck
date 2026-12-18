import SwiftUI

struct MetricBar: Equatable, Identifiable {
    let title: String
    let value: String
    /// De 0 a 1.
    let fraction: Double
    var id: String { title }
}

enum MetricsPresentation {
    private static let locale = Locale(identifier: "pt_BR")

    static func bars(_ metrics: ServerMetrics) -> [MetricBar] {
        var bars: [MetricBar] = []
        if let load = metrics.load, let cpus = metrics.cpus, cpus > 0 {
            let text = load.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
            let value = "\(text) de \(cpus) CPUs"
            bars.append(MetricBar(title: "Carga (1 min)", value: value, fraction: load / Double(cpus)))
        }
        if let used = metrics.memoryUsedKB, let total = metrics.memoryTotalKB, total > 0 {
            let fraction = Double(used) / Double(total)
            bars.append(MetricBar(
                title: "Memória",
                value: "\(gigabytes(used)) de \(gigabytes(total)) GB · \(percent(fraction))",
                fraction: fraction
            ))
        }
        if let used = metrics.diskUsedKB, let total = metrics.diskTotalKB, total > 0 {
            let fraction = Double(used) / Double(total)
            bars.append(MetricBar(
                title: "Disco /",
                value: "\(gigabytes(used)) de \(gigabytes(total)) GB · \(percent(fraction))",
                fraction: fraction
            ))
        }
        if let temperature = metrics.gpuTemperature, let usage = metrics.gpuUsage {
            let value = "\(temperature) °C · uso \(usage)%"
            bars.append(MetricBar(title: "GPU", value: value, fraction: Double(usage) / 100))
        }
        return bars
    }

    static func uptime(_ seconds: Double) -> String {
        switch seconds {
        case ..<3_600: "\(Int(seconds / 60)) min"
        case ..<86_400: "\(Int(seconds / 3_600)) h"
        default: "\(Int(seconds / 86_400)) dias"
        }
    }

    private static func gigabytes(_ kilobytes: Int) -> String {
        let value = Double(kilobytes) / 1_048_576
        return value.formatted(.number.precision(.fractionLength(0...(value < 100 ? 1 : 0))).locale(locale))
    }

    private static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}

struct ServerMetricsView: View {
    let state: ServerMetricsState
    let uptimePrefix: String
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch state {
            case .loading:
                Text("Lendo métricas…")
            case .unavailable:
                Text("Métricas indisponíveis.")
            case let .loaded(metrics, readAt):
                ForEach(MetricsPresentation.bars(metrics)) { bar in
                    HStack(spacing: 8) {
                        Text(bar.title).frame(width: 76, alignment: .leading)
                        ProgressView(value: min(max(bar.fraction, 0), 1))
                            .accessibilityLabel(bar.title)
                        Text(bar.value).frame(width: 130, alignment: .leading)
                    }
                }
                if let seconds = metrics.uptimeSeconds {
                    Text("\(uptimePrefix) \(MetricsPresentation.uptime(seconds)) · métricas lidas "
                        + RelativeTime.label(since: readAt, now: now))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, 44)
        .padding(.trailing, 10)
        .padding(.bottom, 8)
    }
}

#if DEBUG
#Preview("Métricas — lidas") {
    ServerMetricsView(
        state: PreviewData.metrics.map { .loaded($0, readAt: .now) } ?? .unavailable,
        uptimePrefix: "Ligado há",
        now: .now
    )
    .frame(width: 424)
}

#Preview("Métricas — lendo") {
    ServerMetricsView(state: .loading, uptimePrefix: "Ligado há", now: .now).frame(width: 424)
}

#Preview("Métricas — indisponíveis") {
    ServerMetricsView(state: .unavailable, uptimePrefix: "Ligado há", now: .now).frame(width: 424)
}
#endif

import Charts
import SwiftUI

/// Linha de servidor (D10): estado em texto e glifo, gráfico curto e, expandida, as últimas 24 h.
struct ServerLineView: View {
    let row: ServerRow
    let model: PopoverViewModel

    var body: some View {
        let expanded = model.isExpanded(.server(id: row.id))
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Task { await model.toggleExpanded(.server(id: row.id)) }
            } label: {
                HStack(spacing: 10) {
                    IconBadge(symbol: row.isUp ? "checkmark" : "xmark", tint: row.isUp ? .green : .red)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.title)
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                        Text(row.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if row.showsChart {
                        ResponseChart(samples: row.samples, tint: row.isUp ? .green : .red, showsAxes: false)
                            .frame(width: 64, height: 18)
                    }
                    Text(row.timeLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(row.title), \(row.detail)")
            .accessibilityValue(expanded ? "expandido" : "recolhido")

            if expanded {
                if !row.servicesLine.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.servicesTitle).font(.caption.weight(.medium))
                        Text(row.servicesLine).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 44)
                    .padding(.trailing, 10)
                    .padding(.bottom, 6)
                }
                if row.showsChart {
                    ServerDetailView(samples: row.samples)
                }
                if let metrics = row.metrics {
                    ServerMetricsView(state: metrics, uptimePrefix: row.uptimePrefix, now: model.now)
                }
            }
        }
        .background {
            if expanded {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            }
        }
    }
}

struct ServerDetailView: View {
    let samples: [ServerSample]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tempo de resposta HTTP, últimas 24 h")
                .font(.caption.weight(.medium))
            ResponseChart(samples: samples, tint: .accentColor, showsAxes: true)
                .frame(height: 64)
            Text(ServerPresentation.summary(samples))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.leading, 44)
        .padding(.trailing, 10)
        .padding(.bottom, 8)
    }
}

/// Falhas não têm tempo de resposta: ficam fora da linha e entram na disponibilidade.
struct ResponseChart: View {
    let samples: [ServerSample]
    let tint: Color
    let showsAxes: Bool

    var body: some View {
        Chart(samples.filter { $0.milliseconds != nil }, id: \.date) { sample in
            LineMark(x: .value("Horário", sample.date), y: .value("ms", sample.milliseconds ?? 0))
                .foregroundStyle(tint)
        }
        .chartXAxis(showsAxes ? .automatic : .hidden)
        .chartYAxis(showsAxes ? .automatic : .hidden)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Detalhe do servidor — com dados") {
    ServerDetailView(samples: PreviewData.serverSamples).frame(width: 424)
}

#Preview("Detalhe do servidor — sem resposta") {
    ServerDetailView(samples: []).frame(width: 424)
}

#Preview("Gráfico curto") {
    ResponseChart(samples: PreviewData.serverSamples, tint: .green, showsAxes: false)
        .frame(width: 64, height: 18)
        .padding()
}

private struct ServerLinePreview: View {
    let isUp: Bool

    var body: some View {
        ServerLineView(
            row: ServerRow(
                id: UUID(),
                title: "Meu servidor — " + (isUp ? "no ar" : "falhou"),
                detail: isUp ? "HTTP 200, 180 ms" : "HTTP: tempo esgotado",
                isUp: isUp,
                samples: PreviewData.serverSamples
            ),
            model: PopoverViewModel(store: PreviewData.makeEmptyStore(), opener: SystemURLOpener(), now: .now)
        )
        .frame(width: 424)
    }
}

#Preview("Linha de servidor — no ar") { ServerLinePreview(isUp: true) }
#Preview("Linha de servidor — falhou") { ServerLinePreview(isUp: false) }
#endif

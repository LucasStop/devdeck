import Charts
import SwiftUI

/// Linha de servidor (D10): estado em texto e glifo, gráfico curto e, expandida, as últimas 24 h.
struct ServerLineView: View {
    let row: ServerRow
    let model: PopoverViewModel

    var body: some View {
        let expanded = row.isPinned || model.isExpanded(.server(id: row.id))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    Task { await model.toggleExpanded(.server(id: row.id)) }
                } label: {
                    LineBody(state: row.isUp ? .ok : .failed, title: row.title, detail: row.detail)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(row.title), \(row.detail)")
                .accessibilityValue(expanded ? "expandido" : "recolhido")

                // Irmão do botão da linha: botão dentro de botão não recebe clique no macOS.
                Button {
                    Task { await model.togglePin(row.id) }
                } label: {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(row.isPinned ? Color.accentColor : Color.secondary.opacity(0.5))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(row.isPinned ? "Soltar" : "Manter aberto")
                .accessibilityLabel("Manter \(row.title) aberto")
                .accessibilityAddTraits(row.isPinned ? .isSelected : [])
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            if expanded {
                details
            }
        }
        .background {
            if expanded, !row.isPinned {
                RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            }
        }
    }

    @ViewBuilder private var details: some View {
        // Nomes só quando algum parou: com tudo ativo o subtítulo já diz "2 de 2".
        if row.hasStoppedService {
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
        if let command = row.sshCommand {
            HStack(spacing: 8) {
                Button("Copiar comando SSH") { model.copy(command) }
                if let logs = row.logsCommand {
                    Button("Abrir logs") { model.runInTerminal(logs) }
                        .help("Abre o Terminal com o journalctl do serviço vigiado")
                }
            }
            .padding(.leading, 44)
            .padding(.bottom, 8)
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
    var isPinned = false

    var body: some View {
        ServerLineView(
            row: ServerRow(
                id: UUID(),
                title: "Meu servidor — " + (isUp ? "no ar" : "falhou"),
                detail: isUp ? "HTTP 200, 180 ms" : "HTTP: tempo esgotado",
                isUp: isUp,
                samples: PreviewData.serverSamples,
                metrics: isPinned ? PreviewData.metrics.map { .loaded($0, readAt: .now) } : nil,
                uptimePrefix: "Ligado há",
                isPinned: isPinned,
                sshCommand: isPinned ? "ssh devdeck@servidor.exemplo" : nil
            ),
            model: PopoverViewModel(store: PreviewData.makeEmptyStore(), opener: SystemURLOpener(), now: .now)
        )
        .frame(width: 424)
    }
}

#Preview("Linha de servidor — no ar") { ServerLinePreview(isUp: true) }
#Preview("Linha de servidor — falhou") { ServerLinePreview(isUp: false) }
#Preview("Linha de servidor — fixado") { ServerLinePreview(isUp: true, isPinned: true) }
#endif

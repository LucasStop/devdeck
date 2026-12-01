import AppKit
import SwiftUI

extension DeploymentTone {
    var color: Color {
        switch self {
        case .success: .green
        case .failure: .red
        case .progress: .orange
        case .neutral: .secondary
        }
    }
}

/// Popover da menu bar (protótipos D01 a D03): deploys da Vercel, PRs do GitHub, erro por fonte e Ajustes.
struct MenuBarView: View {
    let store: StatusStore

    @Environment(\.openSettings) private var openSettings
    private let opener = SystemURLOpener()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(PopoverViewModel(store: store, opener: opener, now: context.date))
        }
        .padding(8)
        .frame(width: 360)
    }

    @ViewBuilder
    private func content(_ model: PopoverViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.isUnconfigured {
                unconfiguredState
            } else {
                // Fila do GitHub pode trazer até 100 PRs: a área de listas rola, o rodapé fica fixo.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        deploymentsSection(model)
                        Divider().padding(.vertical, 4)
                        pullRequestsSection(model)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: 440)
                Divider().padding(.vertical, 4)
                footer(model)
            }
        }
    }

    // MARK: - Seções

    @ViewBuilder
    private func deploymentsSection(_ model: PopoverViewModel) -> some View {
        sectionHeader("Deploys · Vercel")
        switch model.deploymentSection {
        case .notConfigured:
            tokenMissing("da Vercel")
        case let .failed(message):
            errorBlock(message)
        case .empty:
            emptyText("Nenhum deploy recente.")
        case let .rows(rows):
            ForEach(rows) { row in
                deploymentRow(row, model)
            }
        }
    }

    @ViewBuilder
    private func pullRequestsSection(_ model: PopoverViewModel) -> some View {
        sectionHeader("Pull requests · GitHub", trailing: model.pullRequestSummary)
        switch model.pullRequestSection {
        case .notConfigured:
            tokenMissing("do GitHub")
        case let .failed(message):
            errorBlock(message)
        case .empty:
            emptyText("Nenhum PR aberto.")
        case let .rows(rows):
            ForEach(rows) { row in
                pullRequestRow(row, model)
            }
        }
    }

    private var unconfiguredState: some View {
        VStack(spacing: 8) {
            Text("Nada para mostrar ainda")
                .font(.headline)
            Text("Cole os tokens da Vercel e do GitHub em Ajustes. Eles ficam só no Keychain deste Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Abrir Ajustes", action: showSettings)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 12)
    }

    private func footer(_ model: PopoverViewModel) -> some View {
        HStack(spacing: 12) {
            Text(model.footerText)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Recarregar", action: refresh)
                .buttonStyle(.link)
                .disabled(model.isRefreshing)
            Button("Ajustes…", action: showSettings)
                .buttonStyle(.link)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - Linhas

    private func deploymentRow(_ row: DeploymentRow, _ model: PopoverViewModel) -> some View {
        Button {
            model.open(row.url)
        } label: {
            HStack(spacing: 10) {
                iconBadge(row.symbolName, tint: row.tone.color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.projectName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(row.timeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.projectName), \(row.detail), \(row.timeLabel)")
    }

    private func pullRequestRow(_ row: PullRequestRow, _ model: PopoverViewModel) -> some View {
        Button {
            model.open(row.url)
        } label: {
            HStack(spacing: 10) {
                iconBadge("arrow.triangle.pull", tint: .purple)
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
                Text(row.timeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.title), \(row.detail), \(row.timeLabel)")
    }

    // MARK: - Estados e blocos

    private func sectionHeader(_ title: String, trailing: String? = nil) -> some View {
        HStack {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func iconBadge(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 24, height: 24)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    private func errorBlock(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Abrir Ajustes", action: showSettings)
                    .buttonStyle(.link)
                Button("Tentar de novo", action: refresh)
                    .buttonStyle(.link)
                    .disabled(store.isRefreshing)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func tokenMissing(_ owner: String) -> some View {
        HStack {
            Text("Token \(owner) não configurado.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Abrir Ajustes", action: showSettings)
                .buttonStyle(.link)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
    }

    // MARK: - Ações

    private func refresh() {
        Task { await store.refresh() }
    }

    private func showSettings() {
        NSApplication.shared.activate()
        openSettings()
    }
}

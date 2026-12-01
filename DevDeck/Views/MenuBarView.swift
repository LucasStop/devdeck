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

/// Altura natural da lista, medida por dentro do ScrollView (onGeometryChange é macOS 15; o alvo é 14).
private struct ListHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// Popover da menu bar (D01 v2): abas Vercel e GitHub com contagem, busca da aba ativa,
/// lista com a altura do conteúdo (até 360 pt; acima disso rola) e rodapé sempre visível.
struct MenuBarView: View {
    let store: StatusStore

    @Environment(\.openSettings) private var openSettings
    @State private var tab: PopoverTab = .vercel
    @State private var query = ""
    @State private var listHeight: CGFloat = 0
    private let opener = SystemURLOpener()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(PopoverViewModel(store: store, opener: opener, now: context.date))
        }
        .padding(8)
        .frame(width: 360)
        .onChange(of: tab) { _, _ in query = "" }
        // App de menu bar (LSUIElement) não fica ativo sozinho: sem isso o campo de busca não recebe teclado.
        .onAppear { NSApplication.shared.activate() }
    }

    @ViewBuilder
    private func content(_ model: PopoverViewModel) -> some View {
        if model.isUnconfigured {
            unconfiguredState
        } else {
            VStack(alignment: .leading, spacing: 8) {
                tabPicker(model)
                searchField
                // Altura = conteúdo (inclusive avisos e vazio), até 360 pt; o rodapé fica fora do scroll.
                ScrollView {
                    listContent(model)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GeometryReader { proxy in
                            Color.clear.preference(key: ListHeightKey.self, value: proxy.size.height)
                        })
                }
                .frame(height: min(listHeight, 360))
                .onPreferenceChange(ListHeightKey.self) { listHeight = $0 }
                Divider()
                footer(model)
            }
        }
    }

    // MARK: - Cabeçalho

    private func tabPicker(_ model: PopoverViewModel) -> some View {
        Picker("Fonte", selection: $tab) {
            Text("Vercel \(model.deploymentCount)").tag(PopoverTab.vercel)
            Text("GitHub \(model.pullRequestCount)").tag(PopoverTab.github)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(
                "",
                text: $query,
                prompt: Text(tab == .vercel ? "Buscar projeto" : "Buscar PR ou repositório")
            )
            .textFieldStyle(.plain)
            .labelsHidden()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - Listas

    @ViewBuilder
    private func listContent(_ model: PopoverViewModel) -> some View {
        switch tab {
        case .vercel:
            deploymentList(model.deploymentSection(matching: query), model)
        case .github:
            pullRequestList(model.pullRequestSection(matching: query), model)
        }
    }

    @ViewBuilder
    private func deploymentList(_ section: SourceSection<DeploymentRow>, _ model: PopoverViewModel) -> some View {
        switch section {
        case .notConfigured:
            notice("Token da Vercel não configurado.")
        case .nothingMarked:
            notice("Nenhum projeto marcado. Escolha em Ajustes.")
        case let .failed(message):
            errorBlock(message)
        case .empty:
            emptyText("Nenhum deploy recente.")
        case .noMatch:
            emptyText("Nenhum resultado para a busca.")
        case let .rows(rows):
            ForEach(rows) { row in
                deploymentRow(row, model)
            }
        }
    }

    @ViewBuilder
    private func pullRequestList(_ section: SourceSection<PullRequestRow>, _ model: PopoverViewModel) -> some View {
        switch section {
        case .notConfigured:
            notice("Token do GitHub não configurado.")
        case .nothingMarked:
            notice("Nenhum repositório marcado. Escolha em Ajustes.")
        case let .failed(message):
            errorBlock(message)
        case .empty:
            emptyText("Nenhum PR aberto.")
        case .noMatch:
            emptyText("Nenhum resultado para a busca.")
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
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.title), \(row.detail)")
    }

    // MARK: - Estados e blocos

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

    /// Aviso com ação para Ajustes: token ausente ou nada marcado.
    private func notice(_ text: String) -> some View {
        HStack {
            Text(text)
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

import AppKit
import SwiftUI

/// Popover da menu bar (D01 v2, D08): abas Vercel, GitHub e Workflows com contagem, busca da aba ativa,
/// lista com a altura do conteúdo (até 360 pt; acima disso rola) e rodapé sempre visível.
/// Linhas expansíveis (D06) em `PopoverLines.swift`.
struct MenuBarView: View {
    let store: StatusStore

    @Environment(\.openSettings) private var openSettings
    @State private var tab: PopoverTab
    @State private var query = ""
    private let opener = SystemURLOpener()

    init(store: StatusStore, initialTab: PopoverTab = .vercel) {
        self.store = store
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(PopoverViewModel(store: store, opener: opener, now: context.date))
        }
        .padding(8)
        .frame(width: 360)
        .onChange(of: tab) { _, newTab in
            query = ""
            // A aba Workflows só busca enquanto está aberta (zero custo fora dela).
            if newTab == .workflows { Task { await store.refreshWorkflows() } }
        }
        // App de menu bar (LSUIElement) não fica ativo sozinho: sem isso o campo de busca não recebe teclado.
        .onAppear { NSApplication.shared.activate() }
        // Ao vivo: atualiza ao abrir e a cada 15 s enquanto o popover está aberto (app ativo). Deploys a cada ciclo; PRs no máximo a cada 120 s (limite de busca do GitHub).
        .task {
            if !store.isRefreshing { await refreshLive() }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(store.liveRefreshDelay))
                if NSApplication.shared.isActive, !store.isRefreshing { await refreshLive() }
            }
        }
    }

    /// Ciclo do popover aberto. Workflows só entra com a aba aberta e respeita a própria janela de 120 s.
    private func refreshLive() async {
        await store.refresh(reusingPullRequestsWithin: 120)
        if tab == .workflows { await store.refreshWorkflows() }
    }

    @ViewBuilder
    private func content(_ model: PopoverViewModel) -> some View {
        if model.isUnconfigured {
            unconfiguredState
        } else {
            VStack(alignment: .leading, spacing: 8) {
                PopoverTabPicker(
                    selection: $tab,
                    deploymentCount: model.deploymentCount,
                    pullRequestCount: model.pullRequestCount,
                    workflowCount: model.workflowCount
                )
                PopoverSearchField(query: $query, prompt: searchPrompt)
                // Até 8 linhas: lista sem scroll, na altura natural. Acima disso: ScrollView de 360 pt.
                // Sem medir altura: PreferenceKey não atravessa o ScrollView no macOS e ViewThatFits
                // escolhia o ScrollView com a altura pequena proposta pelo MenuBarExtra (lista sumia).
                if model.listUnits(for: tab, query: query) > 8 {
                    ScrollView { list(model) }
                        .frame(height: 360)
                } else {
                    list(model)
                }
                Divider()
                footer(model)
            }
        }
    }

    // MARK: - Cabeçalho

    private var searchPrompt: String {
        switch tab {
        case .vercel: "Buscar projeto"
        case .github: "Buscar PR ou repositório"
        case .workflows: "Buscar workflow, repositório ou branch"
        }
    }

    // MARK: - Listas

    private func list(_ model: PopoverViewModel) -> some View {
        listContent(model).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Avisos de conta com erro (outra conta trouxe dados) ficam acima da lista.
    @ViewBuilder
    private func listContent(_ model: PopoverViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.accountWarnings(for: tab), id: \.self) { warning in
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            switch tab {
            case .vercel:
                deploymentList(model.deploymentSection(matching: query), model)
            case .github:
                pullRequestList(model.pullRequestSection(matching: query), model)
            case .workflows:
                workflowList(model.workflowSection(matching: query), model)
            }
        }
    }

    @ViewBuilder
    private func deploymentList(_ section: SourceSection<DeploymentRow>, _ model: PopoverViewModel) -> some View {
        switch section {
        case .notConfigured:
            notice("Token da Vercel não configurado.")
        case .loading:
            emptyText("Consultando…")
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
                DeploymentLineView(row: row, model: model)
            }
        }
    }

    @ViewBuilder
    private func pullRequestList(_ section: SourceSection<PullRequestRow>, _ model: PopoverViewModel) -> some View {
        switch section {
        case .notConfigured:
            notice("Token do GitHub não configurado.")
        case .loading:
            emptyText("Consultando…")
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
                PullRequestLineView(row: row, model: model)
            }
        }
    }

    @ViewBuilder
    private func workflowList(_ section: SourceSection<WorkflowRow>, _ model: PopoverViewModel) -> some View {
        switch section {
        case .notConfigured:
            notice("Token do GitHub não configurado.")
        case .loading:
            emptyText("Consultando…")
        case .nothingMarked:
            notice("Nenhum repositório marcado. Escolha em Ajustes.")
        case let .failed(message):
            errorBlock(message)
        case .empty:
            emptyText("Nenhum workflow em andamento.")
        case .noMatch:
            emptyText("Nenhum resultado para a busca.")
        case let .rows(rows):
            ForEach(rows) { row in
                WorkflowLineView(row: row, model: model)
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

    // MARK: - Estados e blocos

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
        Task {
            await store.refresh()
            if tab == .workflows { await store.refreshWorkflows(force: true) }
        }
    }

    private func showSettings() {
        NSApplication.shared.activate()
        openSettings()
    }
}

#if DEBUG
private struct ExpandedMenuBarPreview: View {
    let store: StatusStore
    let lineToExpand: LineKey

    var body: some View {
        MenuBarView(store: store)
            .task {
                await store.refresh()
                if store.expansion.expanded != lineToExpand {
                    await store.toggleExpanded(lineToExpand)
                }
            }
    }
}

/// O canvas dimensiona a janela pelo primeiro layout (antes do refresh assíncrono) e não cresce depois,
/// cortando abas, busca e rodapé. Altura fixa evita isso.
private extension View {
    func previewFrame(height: CGFloat = 300) -> some View {
        frame(height: height, alignment: .top)
    }
}

#Preview("Popover — Com dados") {
    MenuBarView(store: PreviewData.makePopulatedStore())
        .previewFrame()
}

#Preview("Popover — Vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore())
        .previewFrame()
}

#Preview("Popover — Sem tokens") {
    MenuBarView(store: PreviewData.makeUnconfiguredStore())
        .previewFrame()
}

#Preview("Popover — Erro") {
    MenuBarView(store: PreviewData.makeErrorStore())
        .previewFrame()
}

#Preview("Popover — Workflows") {
    MenuBarView(store: PreviewData.makePopulatedStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Workflows vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Workflows erro parcial") {
    MenuBarView(store: PreviewData.makeWorkflowPartialErrorStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Linha expandida") {
    ExpandedMenuBarPreview(
        store: PreviewData.makePopulatedStore(),
        lineToExpand: .deployment(id: PreviewData.buildingDeploymentID)
    )
    .previewFrame(height: 440)
}
#endif

import AppKit
import SwiftUI

/// Popover da menu bar (D01 v2, D08, D09): abas Vercel, GitHub, Workflows, EAS e Servidores com contagem, busca da aba ativa,
/// lista com a altura do conteúdo (até o que cabe na tela; acima disso rola) e rodapé sempre visível.
/// Linhas expansíveis (D06) em `PopoverLines.swift`.
struct MenuBarView: View {
    let store: StatusStore

    @Environment(\.openSettings) private var openSettings
    @State private var tab: PopoverTab
    @State private var query = ""
    @State private var onlyAlerts = false
    private let opener = SystemURLOpener()

    init(store: StatusStore, initialTab: PopoverTab = .vercel) {
        self.store = store
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        // 5 s: o tempo decorrido de build e CI anda com o popover aberto.
        TimelineView(.periodic(from: .now, by: 5)) { context in
            content(PopoverViewModel(store: store, opener: opener, now: context.date, onlyAlerts: onlyAlerts))
        }
        .padding(8)
        .frame(width: 440)
        .onChange(of: tab) { _, newTab in
            query = ""
            // Workflows só busca com GitHub aberto (o chip mostra a contagem).
            if newTab.isGitHub { Task { await store.refreshWorkflows() } }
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

    /// Ciclo do popover aberto. Workflows só entra com GitHub aberto e respeita a própria janela de 120 s.
    private func refreshLive() async {
        await store.refresh(reusingPullRequestsWithin: 120)
        if tab.isGitHub { await store.refreshWorkflows() }
    }

    @ViewBuilder
    private func content(_ model: PopoverViewModel) -> some View {
        if model.isUnconfigured {
            unconfiguredState
        } else {
            VStack(alignment: .leading, spacing: 8) {
                PopoverTabPicker(selection: $tab, badges: badges(model))
                HStack(spacing: 8) {
                    PopoverSearchField(query: $query, prompt: searchPrompt)
                    PopoverChip(title: "Só alertas", isOn: onlyAlerts) { onlyAlerts.toggle() }
                }
                if tab.isGitHub {
                    HStack(spacing: 6) {
                        PopoverChip(title: "PRs", isOn: tab == .github) { tab = .github }
                        PopoverChip(
                            title: model.workflowCount.map { "Workflows · \($0)" } ?? "Workflows",
                            isOn: tab == .workflows
                        ) { tab = .workflows }
                    }
                }
                // Cabe na tela: lista sem scroll, na altura natural. Senão: ScrollView na altura máxima da tela.
                // Sem medir altura: PreferenceKey não atravessa o ScrollView no macOS e ViewThatFits
                // escolhia o ScrollView com a altura pequena proposta pelo MenuBarExtra (lista sumia).
                if model.listUnits(for: tab, query: query) > Int(maxListHeight / 45) {
                    ScrollView { list(model) }
                        .frame(height: maxListHeight)
                } else {
                    list(model)
                }
                Divider()
                footer(model)
            }
        }
    }

    /// Tela menos barra de menu, Dock, cabeçalho e rodapé do popover.
    /// ponytail: estimativa (linha ≈ 45 pt, resto ≈ 200 pt); medir só se a lista vazar da tela.
    private var maxListHeight: CGFloat {
        max(360, (NSScreen.main?.visibleFrame.height ?? 560) - 200)
    }

    // MARK: - Cabeçalho

    private func badges(_ model: PopoverViewModel) -> [PopoverTab: TabBadge] {
        var badges: [PopoverTab: TabBadge] = [:]
        for tab in [PopoverTab.vercel, .github, .eas, .servers] {
            badges[tab] = model.badge(for: tab)
        }
        return badges
    }

    private var searchPrompt: String {
        switch tab {
        case .vercel: "Buscar projeto ou branch"
        case .github: "Buscar PR ou repositório"
        case .workflows: "Buscar workflow, repositório ou branch"
        case .eas: "Buscar projeto ou branch"
        case .servers: "Buscar servidor"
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
            ForEach(model.accountWarnings(for: tab), id: \.text) { warning in
                PopoverNoticeBanner(notice: warning, onFix: fixAccount)
            }
            switch tab {
            case .vercel:
                sectionList(
                    model.deploymentSection(matching: query),
                    notConfigured: "Token da Vercel não configurado.",
                    nothingMarked: "Nenhum projeto marcado. Escolha em Ajustes.",
                    empty: "Nenhum deploy recente."
                ) { DeploymentLineView(row: $0, model: model) }
            case .github:
                sectionList(
                    model.pullRequestSection(matching: query),
                    notConfigured: "Token do GitHub não configurado.",
                    nothingMarked: "Nenhum repositório marcado. Escolha em Ajustes.",
                    empty: "Nenhum PR aberto."
                ) { PullRequestLineView(row: $0, model: model) }
            case .workflows:
                sectionList(
                    model.workflowSection(matching: query),
                    notConfigured: "Token do GitHub não configurado.",
                    nothingMarked: "Nenhum repositório marcado. Escolha em Ajustes.",
                    empty: "Nenhum workflow em andamento."
                ) { WorkflowLineView(row: $0, model: model) }
            case .eas:
                sectionList(
                    model.buildSection(matching: query),
                    notConfigured: "Token da Expo não configurado.",
                    nothingMarked: "Nenhum projeto marcado. Escolha em Ajustes.",
                    empty: "Nenhum build recente."
                ) { BuildLineView(row: $0, model: model) }
            case .servers:
                sectionList(
                    model.serverSection(matching: query),
                    notConfigured: "Nenhum servidor cadastrado.",
                    nothingMarked: "Nenhum servidor cadastrado.",
                    empty: "Nenhum servidor cadastrado."
                ) { ServerLineView(row: $0, model: model) }
            }
        }
    }

    @ViewBuilder
    private func sectionList<Row: Identifiable & Equatable & Sendable>(
        _ section: SourceSection<Row>,
        notConfigured: String,
        nothingMarked: String,
        empty: String,
        @ViewBuilder line: @escaping (Row) -> some View
    ) -> some View {
        switch section {
        case .notConfigured:
            notice(notConfigured)
        case .loading:
            emptyText("Consultando…")
        case .nothingMarked:
            notice(nothingMarked)
        case let .failed(message):
            errorBlock(message, notices: PopoverViewModel(store: store, opener: opener, now: .now)
                .failureNotices(tab))
        case .empty:
            emptyText(onlyAlerts ? "Nada pedindo atenção." : empty)
        case .noMatch:
            emptyText("Nenhum resultado para a busca.")
        case let .rows(rows):
            ForEach(rows) { line($0) }
        }
    }

    private var unconfiguredState: some View {
        VStack(spacing: 8) {
            Text("Nada para mostrar ainda")
                .font(.headline)
            Text("Cole os tokens da Vercel, do GitHub ou da Expo em Ajustes. Eles ficam só no Keychain deste Mac.")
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

    /// Abre Ajustes já na aba do serviço.
    private func fixAccount() {
        let settingsTab: SettingsTab = switch tab {
        case .vercel: .vercel
        case .github, .workflows: .github
        case .eas: .eas
        case .servers: .servers
        }
        UserDefaults.standard.set(settingsTab.rawValue, forKey: SettingsView.requestedTabKey)
        showSettings()
    }

    private func errorBlock(_ message: String, notices: [PopoverNotice]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message)
                .font(.caption)
                .foregroundStyle(notices.allSatisfy(\.isTransient) ? .orange : .red)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if notices.contains(where: \.isFixable) {
                    Button("Corrigir conta", action: fixAccount)
                        .buttonStyle(.link)
                }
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

#Preview("Popover — EAS") {
    MenuBarView(store: PreviewData.makeEASStore(), initialTab: .eas)
        .previewFrame()
}

#Preview("Popover — EAS vazio") {
    MenuBarView(store: PreviewData.makeEASStore(PreviewEASClient(isEmpty: true)), initialTab: .eas)
        .previewFrame()
}

#Preview("Popover — EAS erro") {
    MenuBarView(store: PreviewData.makeEASStore(PreviewEASClient(failure: APIError.unauthorized)), initialTab: .eas)
        .previewFrame()
}

#Preview("Popover — Servidores") {
    MenuBarView(store: PreviewData.makeServerStore(), initialTab: .servers)
        .previewFrame()
}

#Preview("Popover — Servidores sem cadastro") {
    MenuBarView(store: PreviewData.makeEmptyStore(), initialTab: .servers)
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

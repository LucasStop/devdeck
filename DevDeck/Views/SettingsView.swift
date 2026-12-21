import AppKit
import SwiftUI

/// Aba selecionada na janela de Ajustes.
enum SettingsTab: String, Hashable {
    case general
    case github
    case vercel
    case eas
    case servers
}

/// Tela de Ajustes (D04 v2, D07): abas Geral, GitHub e Vercel. Cada aba de serviço começa pela lista de contas.
/// Tokens nunca são exibidos depois de salvos: o campo volta vazio e mostra só o estado.
/// Abas e blocos de cada serviço ficam em `SettingsGitHubTab`, `SettingsVercelTab` e `SettingsAccounts`.
struct SettingsView: View {
    @Bindable var model: SettingsViewModel
    /// Conta que o usuário pediu para remover. Só sai do rascunho após a confirmação; o `Salvar` grava.
    @State var pendingRemoval: Account?
    @State private var selectedTab: SettingsTab
    /// Aba pedida pelo popover ("Corrigir conta"). Consumida assim que a janela a mostra.
    @AppStorage(SettingsView.requestedTabKey) private var requestedTab = ""
    static let requestedTabKey = "settingsTabRequest"

    init(model: SettingsViewModel, initialTab: SettingsTab = .general) {
        self.model = model
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TabView(selection: $selectedTab) {
                generalTab
                    .tabItem { Label("Geral", systemImage: "gearshape") }
                    .tag(SettingsTab.general)
                githubTab
                    .tabItem { Label("GitHub", image: "TabGitHub") }
                    .tag(SettingsTab.github)
                vercelTab
                    .tabItem { Label("Vercel", image: "TabVercel") }
                    .tag(SettingsTab.vercel)
                easTab
                    .tabItem { Label("EAS", image: "TabExpo") }
                    .tag(SettingsTab.eas)
                serversTab
                    .tabItem { Label("Servidores", systemImage: "server.rack") }
                    .tag(SettingsTab.servers)
            }

            if let message = model.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancelar", action: closeWindow)
                    .keyboardShortcut(.cancelAction)
                Button("Aplicar") { Task { await model.save() } }
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 760, idealWidth: 760, minHeight: 560, idealHeight: 700)
        .task { await model.reload() }
        .onChange(of: requestedTab, initial: true) {
            guard let tab = SettingsTab(rawValue: requestedTab) else { return }
            selectedTab = tab
            requestedTab = ""
        }
        .confirmationDialog(
            "Remover conta?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { account in
            Button("Remover \(account.displayName)", role: .destructive) {
                Task { await model.removeAccount(account.id) }
            }
        } message: { account in
            Text("O token e as seleções de \(account.displayName) saem ao clicar em Salvar.")
        }
    }

    // MARK: - Aba Geral

    private var generalTab: some View {
        Form {
            Section("Geral") {
                LabeledContent("Intervalo de atualização") {
                    HStack(spacing: 6) {
                        Text("\(model.intervalSeconds) s")
                            .monospacedDigit()
                        Stepper(
                            "Intervalo de atualização",
                            value: $model.intervalSeconds,
                            in: SettingsViewModel.intervalRange,
                            step: SettingsViewModel.intervalStep
                        )
                        .labelsHidden()
                    }
                }
                Toggle("Abrir ao iniciar sessão", isOn: $model.launchAtLogin)
                Toggle("Notificar quando um deploy ou build falhar", isOn: $model.notifyOnFailure)
            }
            SettingsMutedProjects(model: model)
        }
        .formStyle(.grouped)
    }

    // MARK: - Blocos compartilhados

    func searchField(_ prompt: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // Título vazio + prompt: dentro de Form o título vira rótulo e esconde o campo.
            TextField("", text: text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
                .accessibilityLabel(prompt)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    /// Lista rolável com checkbox por item, mínimo 180 pt e sem altura fixa: cresce com a janela.
    /// Marcar e desmarcar é livre: nada é obrigatório.
    func checkList<Item: Identifiable>(
        _ items: [Item],
        label: KeyPath<Item, String>,
        isChecked: @escaping (Item) -> Bool,
        onToggle: @escaping (Item) -> Void
    ) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(items) { item in
                    Toggle(item[keyPath: label], isOn: Binding(
                        get: { isChecked(item) },
                        set: { _ in onToggle(item) }
                    ))
                    .toggleStyle(.checkbox)
                }
            }
            .padding(8)
        }
        .frame(minHeight: 180, maxHeight: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    /// Atua só sobre o que a busca está mostrando.
    func bulkButtons(_ apply: @escaping (Bool) -> Void) -> some View {
        HStack {
            Button("Marcar todos") { apply(true) }
            Button("Desmarcar todos") { apply(false) }
        }
        .buttonStyle(.link)
        .font(.caption)
    }

    func countHeader(_ title: String, checked: Int, total: Int, unit: String = "marcados") -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(checked) de \(total) \(unit)")
                .monospacedDigit()
        }
    }

    func loadingRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .foregroundStyle(.secondary)
        }
    }

    /// Texto de apoio com link. Markdown do próprio código, sem entrada do usuário.
    func helpText(_ markdown: String) -> some View {
        let text = (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
        return Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // MARK: - Ações

    private func save() {
        Task {
            await model.save()
            if model.errorMessage == nil { closeWindow() }
        }
    }

    private func closeWindow() {
        NSApp.keyWindow?.close()
    }
}

#if DEBUG
#Preview("Ajustes — Geral") {
    SettingsView(model: PreviewData.makeSettingsViewModel(), initialTab: .general)
}

#Preview("Ajustes — Servidores") {
    SettingsView(model: PreviewData.makeSettingsViewModel(), initialTab: .servers)
}

#Preview("Ajustes — EAS") {
    SettingsView(model: PreviewData.makeSettingsViewModel(), initialTab: .eas)
}

#Preview("Ajustes — GitHub com contas") {
    SettingsView(model: PreviewData.makeSettingsViewModel(), initialTab: .github)
}
#endif

import AppKit
import SwiftUI

/// Tela de Ajustes (D04 v2): abas Geral, GitHub e Vercel. Tokens nunca são exibidos depois de salvos:
/// o campo volta vazio e mostra só "salvo".
struct SettingsView: View {
    @Bindable var model: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TabView {
                generalTab
                    .tabItem { Label("Geral", systemImage: "gearshape") }
                githubTab
                    .tabItem { Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right") }
                vercelTab
                    .tabItem { Label("Vercel", systemImage: "triangle.fill") }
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
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 520, idealHeight: 720)
        .task { await model.reload() }
    }

    // MARK: - Abas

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
                Toggle("Notificar quando um deploy falhar", isOn: $model.notifyOnFailure)
            }
        }
        .formStyle(.grouped)
    }

    private var githubTab: some View {
        Form {
            Section {
                tokenRow("Token do GitHub", account: .github, draft: $model.githubDraft)
                helpText("Crie um token classic em [github.com/settings/tokens](https://github.com/settings/tokens) "
                    + "com os escopos repo e read:org. O fine-grained só enxerga uma conta ou organização por token.")
            } header: {
                Text("Token (fica só no Keychain)")
            }

            organizationsSection

            Section {
                searchField("Buscar repositório", text: $model.repositorySearch)
                if model.isLoadingRepositories {
                    loadingRow("Carregando repositórios…")
                } else if let message = model.repositoriesMessage, model.repositories.isEmpty {
                    helpText(message)
                } else {
                    bulkButtons { model.setFilteredRepositories(checked: $0) }
                    checkList(
                        model.filteredRepositories,
                        label: \.fullName,
                        isChecked: { model.isRepositoryMonitored($0.fullName) },
                        onToggle: { model.toggleRepository($0.fullName) }
                    )
                    if model.checkedRepositoryCount == 0 {
                        helpText("Nenhum marcado: o popover não mostra PRs.")
                    }
                }
            } header: {
                countHeader(
                    "Repositórios monitorados",
                    checked: model.checkedRepositoryCount,
                    total: model.repositories.count
                )
            }
        }
        .formStyle(.grouped)
    }

    private var vercelTab: some View {
        Form {
            Section {
                tokenRow("Token da Vercel", account: .vercel, draft: $model.vercelDraft)
                helpText("Crie em [vercel.com/account/tokens](https://vercel.com/account/tokens) "
                    + "com o escopo no time que você quer monitorar.")
            } header: {
                Text("Token (fica só no Keychain)")
            }

            Section {
                Picker("Time", selection: $model.teamDraft) {
                    Text("Pessoal").tag(String?.none)
                    ForEach(model.teams) { team in
                        Text(team.name).tag(String?.some(team.id))
                    }
                }
                .onChange(of: model.teamDraft) { _, _ in
                    Task { await model.loadProjects() }
                }
                if let message = model.teamsMessage {
                    helpText(message)
                }
            } header: {
                Text("Time")
            }

            Section {
                searchField("Buscar projeto", text: $model.projectSearch)
                if model.isLoadingProjects {
                    loadingRow("Carregando projetos…")
                } else if let message = model.projectsMessage, model.projects.isEmpty {
                    helpText(message)
                } else {
                    bulkButtons { model.setFilteredProjects(checked: $0) }
                    checkList(
                        model.filteredProjects,
                        label: \.name,
                        isChecked: { model.isProjectMonitored($0.id) },
                        onToggle: { model.toggleProject($0.id) }
                    )
                    if model.checkedProjectCount == 0 {
                        helpText("Nenhum marcado: o popover não mostra deploys.")
                    }
                }
            } header: {
                countHeader(
                    "Projetos monitorados",
                    checked: model.checkedProjectCount,
                    total: model.projects.count
                )
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Blocos

    private func tokenRow(_ title: String, account: KeychainAccount, draft: Binding<String>) -> some View {
        let saved = model.savedTokens.contains(account)
        return LabeledContent(title) {
            HStack(spacing: 8) {
                SecureField(saved ? "••••••••" : "Cole o token", text: draft)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .accessibilityLabel(title)
                Text(saved ? "✓ salvo" : "não configurado")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func searchField(_ prompt: String, text: Binding<String>) -> some View {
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
    private func checkList<Item: Identifiable>(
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
    private func bulkButtons(_ apply: @escaping (Bool) -> Void) -> some View {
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

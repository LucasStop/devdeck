import SwiftUI

/// Aba Vercel (D07): contas, depois token, rótulo e time da conta selecionada, e os projetos dela.
extension SettingsView {
    var vercelTab: some View {
        SettingsSplit {
            accountsSidebar(.vercel)
        } detail: {
            vercelDetail
        }
    }

    private var vercelDetail: some View {
        Form {
            if let account = model.selectedAccount(for: .vercel) {
                Section { accountHeader(account) }
                Section {
                    accountFields(account, tokenKind: "da Vercel")
                    helpText("Crie em [vercel.com/account/tokens](https://vercel.com/account/tokens) "
                        + "com o escopo no time que você quer monitorar.")
                } header: {
                    Text("Token de \(account.displayName)")
                }
                teamSection
                projectsSection(login: account.displayName)
            } else {
                Section {
                    helpText("Adicione uma conta da Vercel para escolher o time e os projetos.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private var teamSection: some View {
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
    }

    private func projectsSection(login: String) -> some View {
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
                    helpText("Nenhum marcado: o popover não mostra deploys desta conta.")
                }
            }
        } header: {
            countHeader(
                "Projetos de \(login)",
                checked: model.checkedProjectCount,
                total: model.projects.count
            )
        }
    }
}

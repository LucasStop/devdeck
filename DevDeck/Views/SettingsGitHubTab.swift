import SwiftUI

/// Aba GitHub (D07): contas, depois token e rótulo da conta selecionada, organizações e repositórios dela.
extension SettingsView {
    var githubTab: some View {
        SettingsSplit {
            accountsSidebar(.github)
        } detail: {
            githubDetail
        }
    }

    private var githubDetail: some View {
        Form {
            if let account = model.selectedAccount(for: .github) {
                Section { accountHeader(account) }
                Section {
                    accountFields(account, tokenKind: "classic")
                    helpText("Crie um token classic em "
                        + "[github.com/settings/tokens](https://github.com/settings/tokens) "
                        + "com os escopos repo e read:org. "
                        + "O fine-grained só enxerga uma conta ou organização por token.")
                } header: {
                    Text("Token de \(account.displayName)")
                }
                organizationsSection
                repositoriesSection(login: account.displayName)
            } else {
                Section {
                    helpText("Adicione uma conta do GitHub para escolher repositórios e organizações.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func repositoriesSection(login: String) -> some View {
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
                    helpText("Nenhum marcado: o popover não mostra PRs desta conta.")
                }
            }
        } header: {
            countHeader(
                "Repositórios de \(login)",
                checked: model.checkedRepositoryCount,
                total: model.repositories.count
            )
        }
    }
}

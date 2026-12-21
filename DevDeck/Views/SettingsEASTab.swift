import SwiftUI

/// Aba EAS (D11): contas, token da conta selecionada e os projetos monitorados dela.
extension SettingsView {
    var easTab: some View {
        SettingsSplit {
            accountsSidebar(.eas)
        } detail: {
            easDetail
        }
    }

    private var easDetail: some View {
        Form {
            if let account = model.selectedAccount(for: .eas) {
                Section { accountHeader(account) }
                Section {
                    accountFields(account, tokenKind: "da Expo")
                    helpText("Crie um token em [expo.dev/settings/access-tokens]"
                        + "(https://expo.dev/settings/access-tokens). Ele fica só no Keychain.")
                } header: {
                    Text("Token de \(account.displayName)")
                }
                buildProjectsSection
            } else {
                Section {
                    helpText("Adicione uma conta da Expo para escolher os projetos.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private var buildProjectsSection: some View {
        Section {
            if model.isLoadingEASProjects {
                loadingRow("Carregando projetos…")
            } else if let message = model.easProjectsMessage, model.easProjects.isEmpty {
                helpText(message)
            } else {
                checkList(
                    model.easProjects,
                    label: \.name,
                    isChecked: { model.isBuildProjectMonitored($0.id) },
                    onToggle: { model.toggleBuildProject($0.id) }
                )
                helpText("Build que falhar deixa o ícone vermelho e gera notificação.")
            }
        } header: {
            countHeader(
                "Projetos monitorados",
                checked: model.checkedBuildProjectCount,
                total: model.easProjects.count
            )
        }
    }
}

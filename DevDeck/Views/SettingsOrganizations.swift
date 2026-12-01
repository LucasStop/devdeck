import SwiftUI

/// Seção "Organizações (todos os PRs abertos)" da aba GitHub (D04 v3). Sem busca, como no protótipo.
/// Fica fora do corpo de `SettingsView` para o tipo não passar do limite de linhas.
extension SettingsView {
    var organizationsSection: some View {
        Section {
            if model.isLoadingOrganizations {
                loadingRow("Carregando organizações…")
            } else if let message = model.organizationsMessage, model.organizations.isEmpty {
                helpText(message)
            } else if model.organizations.isEmpty {
                helpText("Nenhuma organização nesta conta.")
            } else {
                organizationList
                helpText("Organização marcada traz os PRs abertos de todos os repositórios dela, "
                    + "somados aos repositórios marcados abaixo.")
            }
        } header: {
            countHeader(
                "Organizações de \(model.selectedAccount(for: .github)?.displayName ?? "")",
                checked: model.checkedOrganizationCount,
                total: model.organizations.count,
                unit: "marcadas"
            )
        }
    }

    // ponytail: sem rolagem; com dezenas de orgs, virar checkList rolável
    /// Sem rolagem própria: a caixa tem a altura das linhas, como no protótipo.
    private var organizationList: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(model.organizations) { organization in
                Toggle(organization.login, isOn: Binding(
                    get: { model.isOrganizationMonitored(organization.login) },
                    set: { _ in model.toggleOrganization(organization.login) }
                ))
                .toggleStyle(.checkbox)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }
}

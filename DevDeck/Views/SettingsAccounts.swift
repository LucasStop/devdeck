import SwiftUI

/// Coluna "Contas" de cada aba de serviço (D14): lista selecionável, adicionar e remover.
/// Adicionar e remover mexem só no rascunho; o `Salvar` grava. Remover pede confirmação.
extension SettingsView {
    func accountsSidebar(_ service: AccountService) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Contas")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(model.accounts(for: service)) { account in
                accountRow(account)
            }
            HStack(spacing: 8) {
                SettingsIconButton(symbol: "plus", help: "Adicionar conta") {
                    Task { await model.addAccount(service) }
                }
                SettingsIconButton(symbol: "minus", help: "Remover conta") {
                    pendingRemoval = model.selectedAccount(for: service)
                }
                .disabled(model.selectedAccount(for: service) == nil)
            }
        }
    }

    /// Topo do detalhe: foto, nome e rótulo da conta selecionada.
    func accountHeader(_ account: Account) -> some View {
        HStack(spacing: 10) {
            AccountAvatar(url: account.avatarURL, name: account.displayName, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.displayName)
                    .font(.headline)
                Text(account.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Rótulo e token da conta selecionada. Depois de salvo o campo volta vazio; "revelar" mostra o do Keychain.
    func accountFields(_ account: Account, tokenKind: String) -> some View {
        Group {
            LabeledContent("Rótulo") {
                TextField("", text: Binding(
                    get: { account.label },
                    set: { model.setLabel($0, for: account.id) }
                ), prompt: Text("Pessoal"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
                .accessibilityLabel("Rótulo da conta")
            }
            LabeledContent("Token \(tokenKind)") {
                SettingsTokenField(model: model, account: account, placeholder: placeholder(for: account))
            }
            let status = tokenStatus(account)
            Text(status.text)
                .font(.caption)
                .foregroundStyle(status.color)
        }
    }

    private func accountRow(_ account: Account) -> some View {
        let isSelected = model.selectedAccount(for: account.service)?.id == account.id
        let invalid = model.tokenState(for: account.id) == .invalid
        return Button {
            Task { await model.selectAccount(account.id) }
        } label: {
            HStack(spacing: 8) {
                AccountAvatar(url: account.avatarURL, name: account.displayName)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.displayName)
                    Text(invalid ? "\(account.label) · token inválido" : account.label)
                        .font(.caption)
                        .foregroundStyle(invalid ? Color.red : Color.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.accentColor.opacity(0.15) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func placeholder(for account: Account) -> String {
        model.tokenState(for: account.id) == .notConfigured ? "Cole o token" : "••••••••"
    }

    /// Estado do token no detalhe. Texto digitado e ainda não salvo tem prioridade.
    private func tokenStatus(_ account: Account) -> (text: String, color: Color) {
        if !model.tokenDraft(for: account.id).isEmpty {
            return ("token não salvo", .secondary)
        }
        switch model.tokenState(for: account.id) {
        case .saved: return ("✓ token salvo", .green)
        case .invalid: return ("token inválido", .red)
        case .notConfigured: return ("sem token", .secondary)
        }
    }
}

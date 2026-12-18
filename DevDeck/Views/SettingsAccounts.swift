import SwiftUI

/// Bloco "Contas" no topo de cada aba de serviço (D07): lista selecionável, adicionar e remover.
/// Adicionar e remover mexem só no rascunho; o `Salvar` grava. Remover pede confirmação.
extension SettingsView {
    func accountsSection(_ service: AccountService) -> some View {
        Section {
            ForEach(model.accounts(for: service)) { account in
                accountRow(account)
            }
            HStack {
                Button("＋ Adicionar conta") {
                    Task { await model.addAccount(service) }
                }
                Spacer()
                Button("− Remover") {
                    pendingRemoval = model.selectedAccount(for: service)
                }
                .disabled(model.selectedAccount(for: service) == nil)
            }
            .buttonStyle(.link)
        } header: {
            Text("Contas (tokens ficam só no Keychain)")
        }
    }

    /// Token e rótulo da conta selecionada. O token nunca volta para o campo: depois de salvo, o campo fica vazio.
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
                HStack(spacing: 8) {
                    SecureField("", text: Binding(
                        get: { model.tokenDraft(for: account.id) },
                        set: { model.setTokenDraft($0, for: account.id) }
                    ), prompt: Text(placeholder(for: account)))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .accessibilityLabel("Token de \(account.displayName)")
                    let status = tokenStatus(account)
                    Text(status.text)
                        .font(.caption)
                        .foregroundStyle(status.color)
                }
            }
        }
    }

    private func accountRow(_ account: Account) -> some View {
        let isSelected = model.selectedAccount(for: account.service)?.id == account.id
        let status = tokenStatus(account)
        return Button {
            Task { await model.selectAccount(account.id) }
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(.quaternary)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.displayName)
                    Text(account.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(status.text)
                    .font(.caption)
                    .foregroundStyle(status.color)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.accentColor.opacity(0.15) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func placeholder(for account: Account) -> String {
        model.tokenState(for: account.id) == .notConfigured ? "Cole o token" : "••••••••"
    }

    /// Estado do token na lista e no campo. Texto digitado e ainda não salvo tem prioridade.
    private func tokenStatus(_ account: Account) -> (text: String, color: Color) {
        if !model.tokenDraft(for: account.id).isEmpty {
            return ("token não salvo", .secondary)
        }
        switch model.tokenState(for: account.id) {
        case .saved: return ("✓ token salvo", .secondary)
        case .invalid: return ("token inválido", .red)
        case .notConfigured: return ("sem token", .secondary)
        }
    }
}

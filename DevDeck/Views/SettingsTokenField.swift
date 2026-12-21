import SwiftUI

/// Campo do token com Revelar, Copiar e Testar (D14): ícones; só o primeiro mostra o nome, os outros abrem no hover.
/// O token vem do campo ou do Keychain; nada é gravado aqui.
struct SettingsTokenField: View {
    @Bindable var model: SettingsViewModel
    let account: Account
    let placeholder: String

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 6) {
                field
                ExpandingIconButton(
                    symbol: model.isTokenRevealed(account.id) ? "eye.slash" : "eye",
                    title: model.isTokenRevealed(account.id) ? "Ocultar" : "Revelar",
                    alwaysOpen: true
                ) { model.toggleTokenReveal(for: account.id) }
                ExpandingIconButton(symbol: "doc.on.doc", title: "Copiar") {
                    guard let token = model.currentToken(for: account) else { return }
                    Task { await Clipboard.copySecret(token) }
                }
                .help("Copia o token; a área de transferência é limpa em 60 s")
                .disabled(model.currentToken(for: account) == nil)
                ExpandingIconButton(symbol: "checkmark.shield", title: "Testar", prominent: true) {
                    Task { await model.testToken(for: account.id) }
                }
                .help("Confere o token no serviço sem salvar")
                .disabled(model.tokenTest(for: account.id) == .testing)
            }
            result
        }
    }

    @ViewBuilder private var field: some View {
        let binding = Binding(
            get: { shownToken },
            set: { model.setTokenDraft($0, for: account.id) }
        )
        Group {
            if model.isTokenRevealed(account.id) {
                TextField("", text: binding, prompt: Text(placeholder))
            } else {
                SecureField("", text: binding, prompt: Text(placeholder))
            }
        }
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .frame(width: 200)
        .accessibilityLabel("Token de \(account.displayName)")
    }

    /// Revelado: o token em uso (rascunho ou Keychain). Oculto: só o rascunho, o campo volta vazio depois de salvo.
    private var shownToken: String {
        model.isTokenRevealed(account.id) ? (model.currentToken(for: account) ?? "") : model.tokenDraft(for: account.id)
    }

    @ViewBuilder private var result: some View {
        switch model.tokenTest(for: account.id) {
        case .testing?:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Testando…").foregroundStyle(.secondary)
            }
            .font(.caption)
        case let .succeeded(message)?:
            Label(message, systemImage: "checkmark")
                .font(.caption)
                .foregroundStyle(.green)
        case let .failed(message)?:
            Label(message, systemImage: "xmark")
                .font(.caption)
                .foregroundStyle(.red)
        case nil:
            EmptyView()
        }
    }
}

#if DEBUG
@MainActor
private func tokenFieldPreview(_ test: ConnectionTest?) -> some View {
    let model = PreviewData.makeSettingsViewModel()
    let account = model.accounts(for: .github)[0]
    if let test { model.tokenTools.tests[account.id] = test }
    return SettingsTokenField(model: model, account: account, placeholder: "••••••••")
        .padding()
}

#Preview("Token — sem teste") { tokenFieldPreview(nil) }
#Preview("Token — testando") { tokenFieldPreview(.testing) }
#Preview("Token — válido") { tokenFieldPreview(.succeeded("Válido: conectado como lucasstop")) }
#Preview("Token — recusado") { tokenFieldPreview(.failed("Recusado (401): o token expirou ou foi revogado.")) }
#endif

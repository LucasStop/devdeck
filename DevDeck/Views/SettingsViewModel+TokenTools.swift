import Foundation
import Observation

/// Estado das ferramentas do token nos Ajustes (D14): resultado do teste e quais tokens estão visíveis.
/// Vive só na tela aberta: nada disso é gravado e `reload()` zera tudo.
@MainActor
@Observable
final class TokenTools {
    var tests: [UUID: ConnectionTest] = [:]
    var revealed: Set<UUID> = []

    func reset() {
        tests = [:]
        revealed = []
    }
}

/// Testar, revelar e copiar o token da conta (D14). O token vem do campo (rascunho) ou do Keychain.
extension SettingsViewModel {
    func tokenTest(for id: UUID) -> ConnectionTest? {
        tokenTools.tests[id]
    }

    func isTokenRevealed(_ id: UUID) -> Bool {
        tokenTools.revealed.contains(id)
    }

    func toggleTokenReveal(for id: UUID) {
        if tokenTools.revealed.contains(id) {
            tokenTools.revealed.remove(id)
        } else {
            tokenTools.revealed.insert(id)
        }
    }

    /// Token que as ferramentas usam: o digitado e ainda não salvo; sem rascunho, o do Keychain.
    func currentToken(for account: Account) -> String? {
        let draft = tokenDraft(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines)
        return draft.isEmpty ? readToken(for: account) : draft
    }

    /// Confere o token no serviço (GET do login) sem salvar nada.
    func testToken(for id: UUID) async {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        guard let token = currentToken(for: account) else {
            tokenTools.tests[id] = .failed("Cole o token antes de testar.")
            return
        }
        tokenTools.tests[id] = .testing
        let result: ConnectionTest
        do {
            let login = try await fetchLogin(for: account.service, token: token)
            result = .succeeded("Válido: conectado como \(login)")
        } catch {
            result = .failed(Self.tokenMessage(for: error))
        }
        // Token editado durante o teste apaga o estado: o resultado antigo não volta.
        guard tokenTools.tests[id] == .testing else { return }
        tokenTools.tests[id] = result
    }

    static func tokenMessage(for error: any Error) -> String {
        switch error as? APIError {
        case .unauthorized?: "Recusado (401): o token expirou ou foi revogado."
        case .forbidden?, .accessDenied?: "Sem permissão (403): confira os escopos do token."
        case .rateLimited?: "Limite de uso atingido: tente de novo em instantes."
        case .networkError?: "Sem conexão: não deu para falar com o serviço."
        default: "Não deu para validar: confira se o token está certo."
        }
    }
}

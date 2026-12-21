import Foundation
import Observation

/// Estado das ferramentas do token nos Ajustes (D14): resultado do teste e tokens visíveis.
/// Vive só na tela aberta: nada disso é gravado e `reload()` zera tudo.
@MainActor
@Observable
final class TokenTools {
    var tests: [UUID: ConnectionTest] = [:]
    /// Token salvo lido uma vez ao revelar (vazio se não há). Presente = revelado.
    var revealed: [UUID: String] = [:]
    /// Teste em andamento por conta: só a tentativa mais recente grava o resultado.
    var attempts: [UUID: UUID] = [:]

    func reset() {
        tests = [:]
        revealed = [:]
        attempts = [:]
    }

    func forget(_ id: UUID) {
        tests[id] = nil
        revealed[id] = nil
        attempts[id] = nil
    }
}

/// Testar, revelar e copiar o token da conta (D14). O token vem do campo (rascunho) ou do Keychain.
extension SettingsViewModel {
    func tokenTest(for id: UUID) -> ConnectionTest? {
        tokenTools.tests[id]
    }

    func isTokenRevealed(_ id: UUID) -> Bool {
        tokenTools.revealed[id] != nil
    }

    /// Revelar lê o Keychain uma vez; ocultar descarta a cópia em memória.
    func toggleTokenReveal(for id: UUID) {
        if tokenTools.revealed[id] != nil {
            tokenTools.revealed[id] = nil
        } else if let account = accounts.first(where: { $0.id == id }) {
            tokenTools.revealed[id] = readToken(for: account) ?? ""
        }
    }

    /// Texto do campo com o token revelado: o que foi digitado (mesmo vazio) ou, sem rascunho, o token salvo.
    func revealedText(for id: UUID) -> String {
        tokenDrafts[id] ?? tokenTools.revealed[id] ?? ""
    }

    /// Há token para copiar ou testar, sem tocar o Keychain.
    func hasToken(for account: Account) -> Bool {
        !tokenDraft(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || tokenState(for: account.id) != .notConfigured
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
        let attempt = UUID()
        tokenTools.attempts[id] = attempt
        tokenTools.tests[id] = .testing
        let result: ConnectionTest
        do {
            let login = try await fetchLogin(for: account.service, token: token)
            result = .succeeded("Válido: conectado como \(login)")
        } catch {
            result = .failed(Self.tokenMessage(for: error))
        }
        // Token editado ou novo teste durante a chamada: o resultado antigo não volta.
        guard tokenTools.attempts[id] == attempt else { return }
        tokenTools.attempts[id] = nil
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

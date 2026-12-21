import AppKit
@testable import DevDeck
import Foundation
import Testing

/// Testar, revelar e copiar o token nos Ajustes (D14).
@MainActor
@Suite("Ajustes: ferramentas do token")
struct SettingsTokenToolsTests {
    private let github = TestAccounts.github

    @Test("Testar usa o token salvo e mostra o login")
    func testsSavedToken() async {
        let harness = SettingsHarness.make()

        await harness.model.testToken(for: github.id)

        #expect(harness.model.tokenTest(for: github.id) == .succeeded("Válido: conectado como lucas"))
    }

    @Test("Testar usa o rascunho no lugar do token salvo e não grava nada")
    func testsDraftWithoutSaving() async throws {
        let harness = SettingsHarness.make()
        harness.model.setTokenDraft("token-ruim", for: github.id)

        await harness.model.testToken(for: github.id)

        guard case .failed? = harness.model.tokenTest(for: github.id) else {
            Issue.record("o rascunho inválido deveria falhar")
            return
        }
        #expect(try harness.keychain.read(for: .github) == "github-secret-token")
    }

    @Test("Sem token salvo nem digitado, pede o token")
    func asksForTokenWhenMissing() async {
        let harness = SettingsHarness.make(tokens: [:])

        await harness.model.testToken(for: github.id)

        #expect(harness.model.tokenTest(for: github.id) == .failed("Cole o token antes de testar."))
    }

    @Test("Editar o token apaga o resultado do teste anterior")
    func editingClearsTestResult() async {
        let harness = SettingsHarness.make()
        await harness.model.testToken(for: github.id)

        harness.model.setTokenDraft("outro", for: github.id)

        #expect(harness.model.tokenTest(for: github.id) == nil)
    }

    @Test("Revelar mostra o token do Keychain e o rascunho tem prioridade")
    func revealUsesDraftOverKeychain() {
        let harness = SettingsHarness.make()
        let model = harness.model

        model.toggleTokenReveal(for: github.id)
        #expect(model.isTokenRevealed(github.id))
        #expect(model.currentToken(for: github) == "github-secret-token")

        model.setTokenDraft("  digitado  ", for: github.id)
        #expect(model.currentToken(for: github) == "digitado")

        model.toggleTokenReveal(for: github.id)
        #expect(!model.isTokenRevealed(github.id))
    }

    @Test("Reabrir a tela oculta os tokens e zera os testes")
    func reloadResetsTools() async {
        let harness = SettingsHarness.make()
        harness.model.toggleTokenReveal(for: github.id)
        await harness.model.testToken(for: github.id)

        await harness.model.reload()

        #expect(!harness.model.isTokenRevealed(github.id))
        #expect(harness.model.tokenTest(for: github.id) == nil)
    }

    @Test("Mensagem do teste por tipo de erro")
    func messagesByError() {
        #expect(SettingsViewModel.tokenMessage(for: APIError.unauthorized).contains("401"))
        #expect(SettingsViewModel.tokenMessage(for: APIError.forbidden).contains("403"))
        #expect(SettingsViewModel.tokenMessage(for: APIError.rateLimited(retryAfter: nil)).contains("Limite"))
        #expect(SettingsViewModel.tokenMessage(for: APIError.networkError("x")).contains("conexão"))
        #expect(SettingsViewModel.tokenMessage(for: APIError.invalidResponse).contains("Não deu para validar"))
    }

    @Test("Copiar limpa a área de transferência depois do prazo, só se ninguém copiou outra coisa")
    func clipboardClearsSecret() async {
        let board = NSPasteboard(name: NSPasteboard.Name("devdeck.tests.\(UUID().uuidString)"))

        await Clipboard.copySecret("segredo", to: board, clearAfter: .milliseconds(30))
        #expect(board.string(forType: .string) == nil)

        board.clearContents()
        board.setString("segredo", forType: .string)
        let copying = Task { await Clipboard.copySecret("segredo", to: board, clearAfter: .milliseconds(150)) }
        try? await Task.sleep(for: .milliseconds(30))
        board.clearContents()
        board.setString("outra coisa", forType: .string)
        await copying.value
        #expect(board.string(forType: .string) == "outra coisa")
    }
}

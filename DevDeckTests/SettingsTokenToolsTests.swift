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

    @Test("Revelado, apagar o campo não traz o token salvo de volta")
    func clearingARevealedFieldStaysEmpty() {
        let model = SettingsHarness.make().model
        model.toggleTokenReveal(for: github.id)
        #expect(model.revealedText(for: github.id) == "github-secret-token")

        model.setTokenDraft("", for: github.id)

        #expect(model.revealedText(for: github.id).isEmpty)
    }

    @Test("Copiar e Testar sabem se há token sem ler o Keychain")
    func hasTokenFromMemory() {
        let withToken = SettingsHarness.make().model
        #expect(withToken.hasToken(for: github))
        let empty = SettingsHarness.make(tokens: [:]).model
        #expect(!empty.hasToken(for: github))
        empty.setTokenDraft("  ", for: github.id)
        #expect(!empty.hasToken(for: github))
        empty.setTokenDraft("novo", for: github.id)
        #expect(empty.hasToken(for: github))
    }

    @Test("Aplicar oculta os tokens revelados e apaga os resultados de teste")
    func saveResetsTools() async {
        let harness = SettingsHarness.make()
        harness.model.toggleTokenReveal(for: github.id)
        await harness.model.testToken(for: github.id)

        await harness.model.save()

        #expect(!harness.model.isTokenRevealed(github.id))
        #expect(harness.model.tokenTest(for: github.id) == nil)
    }

    @Test("Remover a conta esquece o estado do token dela")
    func removingAccountForgetsTools() async {
        let harness = SettingsHarness.make()
        harness.model.toggleTokenReveal(for: github.id)
        await harness.model.testToken(for: github.id)

        await harness.model.removeAccount(github.id)

        #expect(!harness.model.isTokenRevealed(github.id))
        #expect(harness.model.tokenTest(for: github.id) == nil)
    }

    @Test("Resultado atrasado de um teste antigo não sobrescreve o do token novo")
    func staleTestResultIsDropped() async {
        let harness = SettingsHarness.make()
        let model = harness.model
        let old = Task { await model.testToken(for: github.id) }
        model.setTokenDraft("token-ruim", for: github.id)
        await model.testToken(for: github.id)
        await old.value

        guard case .failed? = model.tokenTest(for: github.id) else {
            Issue.record("o resultado do token novo (recusado) deveria ficar")
            return
        }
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

    @Test("Copiar marca o segredo como oculto e transitório e o limpa depois do prazo")
    func clipboardMarksAndClearsSecret() async {
        let board = NSPasteboard(name: NSPasteboard.Name("devdeck.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }

        let copying = Task { await Clipboard.copySecret("segredo", to: board, clearAfter: .milliseconds(300)) }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(board.string(forType: .string) == "segredo")
        #expect(board.types?.contains(Clipboard.concealedType) == true)
        #expect(board.types?.contains(Clipboard.transientType) == true)
        await copying.value
        #expect(board.string(forType: .string) == nil)
    }

    @Test("Copiar cancelado também limpa; copiar outra coisa no meio preserva a nova")
    func clipboardCancelAndOverwrite() async {
        let board = NSPasteboard(name: NSPasteboard.Name("devdeck.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }

        let cancelled = Task { await Clipboard.copySecret("segredo", to: board, clearAfter: .seconds(30)) }
        try? await Task.sleep(for: .milliseconds(50))
        cancelled.cancel()
        await cancelled.value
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

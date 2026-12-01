@testable import DevDeck
import Foundation
import Testing

/// Contas, tokens e gravação dos Ajustes (D07). Seleção e listas estão em `SettingsViewModelSelectionTests`.
@MainActor
@Suite("SettingsViewModel: contas e tokens")
struct SettingsViewModelTests {
    @Test("Token vai só para o Keychain: não aparece nas preferências e o campo volta vazio")
    func tokenStaysOutOfPreferences() async throws {
        let harness = SettingsHarness.make(tokens: [:])
        harness.model.setTokenDraft("vercel-secret-token", for: TestAccounts.vercel.id)
        harness.model.setTokenDraft("github-secret-token", for: TestAccounts.github.id)

        await harness.model.save()

        #expect(try harness.keychain.read(for: .vercel) == "vercel-secret-token")
        #expect(try harness.keychain.read(for: .github) == "github-secret-token")
        let stored = harness.preferences.values.values.map { String(describing: $0) }
        #expect(stored.allSatisfy { !$0.contains("secret-token") })
        #expect(harness.model.tokenDraft(for: TestAccounts.vercel.id).isEmpty)
        #expect(harness.model.tokenState(for: TestAccounts.vercel.id) == .saved)
        #expect(harness.model.tokenState(for: TestAccounts.github.id) == .saved)
    }

    @Test("Campo de token vazio não apaga o token já salvo")
    func emptyDraftKeepsSavedToken() async throws {
        let harness = SettingsHarness.make()

        await harness.model.save()

        #expect(try harness.keychain.read(for: .vercel) == "vercel-secret-token")
        #expect(harness.model.tokenState(for: TestAccounts.vercel.id) == .saved)
    }

    @Test("Login da conta é preenchido ao salvar o token (GET /user ou /v2/user)")
    func loginResolvedAfterSave() async throws {
        let unresolved = Account(id: TestAccounts.vercel.id, service: .vercel, label: "Pessoal", login: nil)
        let harness = SettingsHarness.make(tokens: [:], accounts: [TestAccounts.github, unresolved])
        harness.model.setTokenDraft("vercel-secret-token", for: unresolved.id)

        await harness.model.save()

        let saved = try #require(harness.settings.account(id: unresolved.id))
        #expect(saved.login == "lucas")
        #expect(saved.displayName == "lucas")
    }

    @Test("Token que não valida: a conta mostra token inválido e mantém o rótulo e o login anterior")
    func invalidTokenMarksAccount() async throws {
        let harness = SettingsHarness.make(
            tokens: [:],
            github: SettingsHarness.makeGitHub(logins: [:])
        )
        harness.model.setTokenDraft("token-ruim", for: TestAccounts.github.id)

        await harness.model.save()

        #expect(harness.model.tokenState(for: TestAccounts.github.id) == .invalid)
        let stored = try #require(harness.settings.account(id: TestAccounts.github.id))
        #expect(stored.label == "Pessoal")
        #expect(stored.login == "lucas")
    }

    @Test("Adicionar conta é rascunho até Salvar; ao salvar, token e conta vão para o Keychain e para as preferências")
    func addAccountIsDraftUntilSave() async throws {
        let harness = SettingsHarness.make(
            github: SettingsHarness.makeGitHub(logins: ["work-token": "empresa-x"])
        )

        await harness.model.addAccount(.github)
        let newAccount = try #require(harness.model.accounts(for: .github).last)
        #expect(harness.model.selectedAccount(for: .github)?.id == newAccount.id)
        #expect(harness.settings.accounts(for: .github).count == 1)

        harness.model.setTokenDraft("work-token", for: newAccount.id)
        await harness.model.save()

        #expect(try harness.keychain.read(for: newAccount.keychainAccount) == "work-token")
        #expect(harness.settings.accounts(for: .github).count == 2)
        #expect(harness.settings.account(id: newAccount.id)?.login == "empresa-x")
        #expect(harness.model.tokenState(for: newAccount.id) == .saved)
    }

    @Test("Remover conta é rascunho até Salvar; ao salvar, token e seleção saem do Keychain e das preferências")
    func removeAccountDeletesTokenAndSelectionOnSave() async throws {
        let workToken = KeychainAccount.token(for: TestAccounts.workGitHub)
        let harness = SettingsHarness.make(
            tokens: [workToken: "work-token"],
            accounts: [TestAccounts.github, TestAccounts.workGitHub]
        )
        harness.settings.setSelection(
            AccountSelection(repositories: ["empresa-x/api"]),
            for: TestAccounts.workGitHub.id
        )
        await harness.model.reload()

        await harness.model.removeAccount(TestAccounts.workGitHub.id)
        #expect(harness.model.accounts(for: .github).map(\.id) == [TestAccounts.github.id])
        #expect(try harness.keychain.read(for: workToken) == "work-token")
        #expect(harness.settings.accounts.count == 2)

        await harness.model.save()

        #expect(try harness.keychain.read(for: workToken) == nil)
        #expect(harness.settings.account(id: TestAccounts.workGitHub.id) == nil)
        #expect(harness.settings.selection(for: TestAccounts.workGitHub.id) == AccountSelection())
        #expect(harness.settings.accounts(for: .github).map(\.id) == [TestAccounts.github.id])
    }

    @Test("Remover a conta selecionada seleciona a próxima do mesmo serviço")
    func removingSelectedAccountSelectsNext() async {
        let harness = SettingsHarness.make(accounts: [TestAccounts.github, TestAccounts.workGitHub])
        await harness.model.reload()
        #expect(harness.model.selectedAccount(for: .github)?.id == TestAccounts.github.id)

        await harness.model.removeAccount(TestAccounts.github.id)

        #expect(harness.model.selectedAccount(for: .github)?.id == TestAccounts.workGitHub.id)
    }

    @Test("Remover conta sem salvar volta ao reabrir a tela")
    func removeIsDiscardedOnReopen() async {
        let harness = SettingsHarness.make(accounts: [TestAccounts.github, TestAccounts.workGitHub])
        await harness.model.reload()

        await harness.model.removeAccount(TestAccounts.workGitHub.id)
        await harness.model.reload()

        #expect(harness.model.accounts(for: .github).count == 2)
    }

    @Test("Rótulo editado persiste ao salvar")
    func labelPersists() async throws {
        let harness = SettingsHarness.make()
        await harness.model.reload()

        harness.model.setLabel("Trabalho", for: TestAccounts.github.id)
        await harness.model.save()

        #expect(try #require(harness.settings.account(id: TestAccounts.github.id)).label == "Trabalho")
    }

    @Test("Salvar grava preferências, avisa a tela e reinicia o polling pelo callback")
    func savePersistsAndNotifies() async {
        let harness = SettingsHarness.make()
        harness.model.intervalSeconds = 120
        harness.model.notifyOnFailure = false
        harness.model.launchAtLogin = true

        await harness.model.save()

        #expect(harness.settings.refreshIntervalSeconds == 120)
        #expect(harness.settings.notifyOnFailure == false)
        #expect(harness.settings.launchAtLogin)
        #expect(harness.loginItem.requests == [true])
        #expect(harness.saves.count == 1)
    }

    @Test("Reabrir a tela descarta rascunhos de intervalo não salvos")
    func reopeningDiscardsIntervalDraft() async {
        let harness = SettingsHarness.make()
        await harness.model.reload()
        harness.model.intervalSeconds = 300

        await harness.model.reload()

        #expect(harness.model.intervalSeconds == 60)
    }
}

@testable import DevDeck
import Foundation
import Testing

/// Chave do token por conta (D07): "<serviço>.<uuid>", então duas contas do mesmo serviço nunca se misturam.
@Suite("Account")
struct AccountModelTests {
    @Test("Chave do Keychain é <serviço>.<uuid>, única por conta")
    func keychainKeyIsPerAccount() {
        let github = TestAccounts.github
        let work = TestAccounts.workGitHub

        #expect(github.keychainAccount.rawValue == "github.\(github.id.uuidString)")
        #expect(work.keychainAccount.rawValue == "github.\(work.id.uuidString)")
        #expect(github.keychainAccount != work.keychainAccount)
    }

    @Test("Chave antiga não colide com a chave de conta")
    func legacyKeysDoNotCollide() {
        #expect(KeychainAccount.legacyGitHub != TestAccounts.github.keychainAccount)
        #expect(KeychainAccount.legacyVercel != TestAccounts.vercel.keychainAccount)
    }

    @Test("Nome exibido é o login quando existe, senão o rótulo")
    func displayNameFallsBackToLabel() {
        let withLogin = Account(id: UUID(), service: .github, label: "Trabalho", login: "empresa-x")
        let withoutLogin = Account(id: UUID(), service: .github, label: "Trabalho", login: nil)

        #expect(withLogin.displayName == "empresa-x")
        #expect(withoutLogin.displayName == "Trabalho")
    }
}

@testable import DevDeck
import Foundation
import Testing

/// Foto da conta da Expo: só `https` com host, e atualizada quando o token da conta muda.
@MainActor
@Suite("EAS: foto da conta")
struct EASPhotoTests {
    private let account = Account(
        id: UUID(uuidString: "55555555-5555-4555-8555-555555555555") ?? UUID(),
        service: .eas, label: "Pessoal", login: "acme", photoURL: "https://cdn.example.com/antiga.png"
    )

    @Test("Só https com host vira foto")
    func acceptsOnlyHTTPS() {
        #expect(EASClient.httpsURL("https://cdn.example.com/a.png") == "https://cdn.example.com/a.png")
        #expect(EASClient.httpsURL("http://cdn.example.com/a.png") == nil)
        #expect(EASClient.httpsURL("file:///etc/passwd") == nil)
        #expect(EASClient.httpsURL("https://") == nil)
        #expect(EASClient.httpsURL("sem esquema") == nil)
    }

    @Test("A foto da conta com URL que não é https não vira imagem")
    func avatarIgnoresUnsafeURL() {
        var unsafe = account
        unsafe.photoURL = "http://cdn.example.com/a.png"
        #expect(unsafe.avatarURL == nil)
        #expect(account.avatarURL?.absoluteString == "https://cdn.example.com/antiga.png")
    }

    @Test("Salvar um token novo da conta da Expo busca a foto de novo")
    func newTokenRefreshesPhoto() async {
        let eas = FakeEASClient(photo: "https://cdn.example.com/nova.png")
        let harness = SettingsHarness.make(tokens: [.token(for: account): "expo-antigo"], accounts: [account], eas: eas)
        harness.model.setTokenDraft("expo-novo", for: account.id)

        await harness.model.save()

        let saved = harness.settings.accounts.first { $0.id == account.id }
        #expect(saved?.photoURL == "https://cdn.example.com/nova.png")
    }
}

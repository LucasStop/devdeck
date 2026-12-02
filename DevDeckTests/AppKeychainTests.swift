@testable import DevDeck
import Testing

@Suite("AppKeychain")
struct AppKeychainTests {
    @Test("Em SwiftUI Previews usa o Keychain em memória, sem tocar o do sistema")
    func previewsUseInMemoryKeychain() {
        #expect(AppKeychain.make(environment: ["XCODE_RUNNING_FOR_PREVIEWS": "1"]) is PreviewKeychainStore)
    }

    @Test("Fora de Previews usa o Keychain do sistema")
    func normalRunUsesSystemKeychain() {
        #expect(AppKeychain.make(environment: [:]) is SystemKeychainStore)
        #expect(AppKeychain.make(environment: ["XCODE_RUNNING_FOR_PREVIEWS": "0"]) is SystemKeychainStore)
    }
}

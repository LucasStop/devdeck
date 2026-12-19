@testable import DevDeck
import Foundation
import Testing

struct AccountAvatarTests {
    private func account(_ service: AccountService, login: String?, photo: String? = nil) -> Account {
        Account(id: UUID(), service: service, label: "x", login: login, photoURL: photo)
    }

    @Test func buildsTheAvatarURLPerService() {
        #expect(account(.github, login: "acme").avatarURL?.absoluteString == "https://github.com/acme.png?size=64")
        #expect(account(.vercel, login: "acme").avatarURL?.absoluteString
            == "https://vercel.com/api/www/avatar/?u=acme&s=64")
        #expect(account(.eas, login: "acme", photo: "https://x.test/a.png").avatarURL?.host() == "x.test")
        #expect(account(.eas, login: "acme").avatarURL == nil)
        #expect(account(.github, login: nil).avatarURL == nil)
    }
}

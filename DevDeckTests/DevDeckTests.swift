@testable import DevDeck
import Testing

@Suite("DevDeck setup")
struct DevDeckTests {
    @Test("App target links cleanly")
    func appTargetLinks() {
        #expect(Bool(true))
    }
}

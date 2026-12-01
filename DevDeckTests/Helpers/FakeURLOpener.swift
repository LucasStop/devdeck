@testable import DevDeck
import Foundation

@MainActor
final class FakeURLOpener: URLOpening {
    private(set) var openedURLs: [URL] = []

    func open(_ url: URL) {
        openedURLs.append(url)
    }
}

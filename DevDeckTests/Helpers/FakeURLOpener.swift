@testable import DevDeck
import Foundation

@MainActor
final class FakeURLOpener: URLOpening {
    private(set) var openedURLs: [URL] = []

    func open(_ url: URL) {
        openedURLs.append(url)
    }

    private(set) var copied: [String] = []
    private(set) var commands: [String] = []

    func copy(_ text: String) {
        copied.append(text)
    }

    func runInTerminal(_ command: String) {
        commands.append(command)
    }
}

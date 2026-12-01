@testable import DevDeck
import Foundation
import Testing

@MainActor
@Suite("Ações da linha expandida")
struct LineActionsTests {
    @Test("Tocar expande o deploy, e o botão Abrir chama o URLOpener com a URL dele")
    func openButtonCallsOpener() async throws {
        let deployment = try makeDeployment(id: "d1", state: .building, createdAt: 100)
        let store = StatusStore(
            keychain: FakeKeychainStore([.vercel: "test-vercel-token"]),
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: [deployment]]),
            github: FakeGitHubClient(),
            settings: makeSettings(monitored: [project.id])
        )
        await store.refresh()
        let opener = FakeURLOpener()
        let model = PopoverViewModel(store: store, opener: opener, now: Date(timeIntervalSince1970: 200))

        await model.toggleExpanded(.deployment(id: "d1"))

        #expect(model.isExpanded(.deployment(id: "d1")))
        let detail = try #require(model.lineDetail(for: .deployment(id: "d1")))
        #expect(detail.headline.hasPrefix("Construindo há 1m 40s"))

        model.open(deployment.url)

        #expect(opener.openedURLs == [deployment.url])
    }
}

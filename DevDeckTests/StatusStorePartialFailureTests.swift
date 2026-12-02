@testable import DevDeck
import Foundation
import Testing

/// Falha parcial da busca de PRs (issue #55): uma org sem acesso não apaga o resto, e o limite de taxa vira espera.
@MainActor
@Suite("StatusStore: falha parcial do GitHub")
struct StatusStorePartialFailureTests {
    private static let tokens: [KeychainAccount: String] = [.vercel: "vercel-test", .github: "github-test"]

    private static func makeStore(github: FakeGitHubClient, settings: SettingsStore) -> StatusStore {
        StatusStore(keychain: FakeKeychainStore(tokens), vercel: FakeVercelClient(), github: github, settings: settings)
    }

    @Test("Org sem acesso não derruba a fila: PRs dos repositórios e das outras orgs carregam e o aviso nomeia a org")
    @MainActor
    func organizationFailureKeepsOtherSources() async throws {
        let own = try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored)
        let other = try makePullRequest(id: 2, number: 7, repository: "ok-org/api", role: .organization)
        let store = Self.makeStore(
            github: FakeGitHubClient(
                pullRequests: [own],
                organizationPullRequests: ["ok-org": [other]],
                organizationErrors: ["blocked-org": APIError.accessDenied(reason: "SAML enforcement")]
            ),
            settings: makeSettings(repositories: ["acme/devdeck"], organizations: ["blocked-org", "ok-org"])
        )

        await store.refresh()

        #expect(store.pullRequests.map(\.id) == [1, 2])
        #expect(store.pullRequestsOutcome.isFailed == false)
        let partial = try #require(store.pullRequestAccounts.first?.partialErrors)
        #expect(partial.map(\.scope) == ["blocked-org"])
    }

    @Test("Limite de taxa do GitHub alonga a espera do refresh com o popover aberto")
    @MainActor
    func rateLimitExtendsLiveRefreshDelay() async {
        let store = Self.makeStore(
            github: FakeGitHubClient(error: APIError.rateLimited(retryAfter: 90)),
            settings: makeSettings(organizations: ["pucpr-labs"])
        )
        #expect(store.liveRefreshDelay == 15)

        await store.refresh()

        #expect(store.liveRefreshDelay == 90)
    }

    @Test("Refresh rápido reaproveita os PRs buscados há pouco; sem janela, busca de novo")
    func throttledRefreshReusesPullRequests() async throws {
        let calls = CallLog()
        let store = Self.makeStore(
            github: FakeGitHubClient(
                pullRequests: [try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored)],
                searchCalls: calls
            ),
            settings: makeSettings(repositories: ["acme/devdeck"])
        )

        await store.refresh()
        await store.refresh(reusingPullRequestsWithin: 60)
        #expect(calls.count == 1)
        #expect(store.pullRequests.map(\.id) == [1])

        await store.refresh()
        #expect(calls.count == 2)
    }
}

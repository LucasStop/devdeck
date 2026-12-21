@testable import DevDeck
import Foundation
import Testing

private let easProject = EASProject(id: "app_1", name: "Meu App", slug: "meu-app", account: "acme")

private func build(
    _ id: String,
    _ state: EASBuildState,
    platform: String = "IOS",
    at seconds: TimeInterval = 0
) -> EASBuild {
    EASBuild(
        id: id,
        project: easProject,
        profile: "production",
        platform: platform,
        state: state,
        branch: "main",
        createdAt: Date(timeIntervalSince1970: seconds)
    )
}

private func client(fixture: String? = nil, body: String = "") throws -> EASClient {
    let data = try fixture.map(FixtureLoader.load) ?? Data(body.utf8)
    let session = StubURLProtocol.makeSession { request in
        let url = try #require(request.url)
        #expect(request.httpMethod == "POST")
        #expect(url.absoluteString == "https://api.expo.dev/graphql")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-expo-token")
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        )
        return (response, data)
    }
    return EASClient(httpClient: session)
}

struct EASClientTests {
    @Test func decodesBuildsAndTrimsGitRef() async throws {
        let builds = try await client(fixture: "eas_builds")
            .fetchBuilds(project: easProject, token: "test-expo-token", limit: 5)

        #expect(builds.map(\.state) == [.errored, .unknown])
        #expect(builds.first?.branch == "main")
        #expect(builds.first?.commit?.message == "chore: atualiza dependências nativas")
        #expect(builds.first?.commit?.author == "Bruno Lima")
        #expect(builds.first?.commit?.sha == "9e4b2d1")
        #expect(builds.last?.commit == nil)
        #expect(builds.first?.url.absoluteString == "https://expo.dev/accounts/acme/projects/meu-app/builds/b1")
    }

    @Test func decodesProjectsOfEveryAccount() async throws {
        let projects = try await client(fixture: "eas_projects").fetchProjects(token: "test-expo-token")

        #expect(projects == [easProject])
    }

    @Test func graphQLErrorWithStatus200Fails() async throws {
        let failing = try client(body: #"{"errors":[{"message":"denied"}]}"#)

        await #expect(throws: APIError.invalidResponse) {
            _ = try await failing.fetchProjects(token: "test-expo-token")
        }
    }
}

struct EASStatusTests {
    @Test func notifiesNewFailureOnceAfterBaseline() {
        var tracker = DeployFailureTracker()
        let failed = { (build: EASBuild) in build.state == .errored }

        #expect(tracker.record([build("old", .errored)], isFailed: failed).isEmpty)
        let builds = [build("old", .errored), build("new", .errored)]
        #expect(tracker.record(builds, isFailed: failed).map(\.id) == ["new"])
        #expect(tracker.record(builds, isFailed: failed).isEmpty)
    }

    @MainActor
    @Test func onlyLatestBuildOfEachTargetTurnsIconRed() {
        func status(_ builds: [EASBuild]) -> MenuBarStatus {
            StatusStore.aggregate(
                loadedDeployments: [],
                deploymentsFailed: false,
                pullRequestsFailed: false,
                loadedBuilds: builds
            )
        }

        #expect(status([build("a", .errored, at: 1), build("b", .finished, at: 2)]) == .ok)
        #expect(status([build("a", .errored, at: 1), build("b", .finished, platform: "ANDROID", at: 2)]) == .failed)
    }
}

private let account = Account(id: UUID(), service: .eas, label: "Pessoal", login: nil)
private let otherAccount = Account(id: UUID(), service: .eas, label: "Outra", login: nil)

@MainActor
private func makeStore(
    eas: FakeEASClient,
    accounts: [Account] = [account],
    notifications: FakeNotificationService = FakeNotificationService(),
    notify: Bool = true,
    monitored: Set<String> = [easProject.id]
) -> StatusStore {
    let settings = makeSettings(accounts: accounts)
    settings.notifyOnFailure = notify
    for each in accounts {
        settings.setSelection(AccountSelection(projectIds: monitored), for: each.id)
    }
    let tokens = Dictionary(uniqueKeysWithValues: accounts.map { ($0.keychainAccount, "token-\($0.label)") })
    return StatusStore(
        keychain: FakeKeychainStore(tokens),
        vercel: FakeVercelClient(),
        github: FakeGitHubClient(),
        settings: settings,
        notifications: notifications,
        eas: eas
    )
}

private func client(_ builds: [EASBuild]) -> FakeEASClient {
    FakeEASClient(projects: [easProject], buildsByProject: [easProject.id: builds])
}

@MainActor
private func rows(_ store: StatusStore) -> SourceSection<BuildRow> {
    PopoverViewModel(store: store, opener: FakeURLOpener(), now: .now).buildSection(matching: "")
}

@MainActor
struct EASStoreTests {
    @Test func newFailureNotifiesOnceAndTurnsIconRed() async {
        let notifications = FakeNotificationService()
        let settings = makeSettings(accounts: [account])
        settings.setSelection(AccountSelection(projectIds: [easProject.id]), for: account.id)
        var eas = client([build("ok", .finished, at: 1)])
        let shared = SharedEASClient(eas)
        let store = StatusStore(
            keychain: FakeKeychainStore([account.keychainAccount: "t"]),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(),
            settings: settings,
            notifications: notifications,
            eas: shared
        )
        await store.refresh()
        #expect(store.status == .ok)

        eas.buildsByProject = [easProject.id: [build("bad", .errored, at: 2)]]
        shared.current = eas
        await store.refresh()
        await store.refresh()

        #expect(store.status == .failed)
        #expect(notifications.notifiedBuilds.map(\.id) == ["bad"])
    }

    @Test func notificationSettingOffSuppresses() async {
        let notifications = FakeNotificationService()
        let shared = SharedEASClient(client([]))
        let settings = makeSettings(accounts: [account])
        settings.notifyOnFailure = false
        settings.setSelection(AccountSelection(projectIds: [easProject.id]), for: account.id)
        let store = StatusStore(
            keychain: FakeKeychainStore([account.keychainAccount: "t"]),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(),
            settings: settings,
            notifications: notifications,
            eas: shared
        )
        await store.refresh()
        shared.current = client([build("bad", .errored)])
        await store.refresh()

        #expect(notifications.notifiedBuilds.isEmpty)
    }

    @Test func oneFailingAccountKeepsTheOthers() async {
        var eas = client([build("ok", .finished)])
        eas.failingTokens = ["token-Outra"]
        let store = makeStore(eas: eas, accounts: [account, otherAccount])

        await store.refresh()

        #expect(store.builds.map(\.id) == ["ok"])
        #expect(store.buildsOutcome.isFailed)
    }

    @Test func listShowsOnlyLatestBuildOfEachTarget() async {
        let store = makeStore(eas: client([build("old", .errored, at: 1), build("new", .finished, at: 2)]))
        await store.refresh()

        guard case let .rows(items) = rows(store) else {
            Issue.record("esperava linhas")
            return
        }
        #expect(items.map(\.id) == ["new"])
    }

    @Test func sectionStates() async {
        let unconfigured = makeStore(eas: client([]), accounts: [])
        let unmarked = makeStore(eas: client([]), monitored: [])
        let empty = makeStore(eas: client([]))
        var broken = client([])
        broken.failingTokens = ["token-Pessoal"]
        let failed = makeStore(eas: broken)
        for store in [unconfigured, unmarked, empty, failed] {
            await store.refresh()
        }

        #expect(rows(unconfigured) == .notConfigured)
        #expect(rows(unmarked) == .nothingMarked)
        #expect(rows(empty) == .empty)
        if case .failed = rows(failed) {} else { Issue.record("esperava erro") }
    }
}

/// Cliente que troca de resposta entre refreshes.
private final class SharedEASClient: EASClientProtocol, @unchecked Sendable {
    var current: FakeEASClient

    init(_ current: FakeEASClient) {
        self.current = current
    }

    func fetchLogin(token: String) async throws -> String { try await current.fetchLogin(token: token) }

    func fetchProjects(token: String) async throws -> [EASProject] {
        try await current.fetchProjects(token: token)
    }

    func fetchBuilds(project: EASProject, token: String, limit: Int) async throws -> [EASBuild] {
        try await current.fetchBuilds(project: project, token: token, limit: limit)
    }
}

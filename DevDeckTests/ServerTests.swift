@testable import DevDeck
import Foundation
import Testing

private struct FakeHealthChecker: HTTPHealthChecking {
    var health: HTTPHealth = .up(code: 200, milliseconds: 100)

    func check(_ url: URL) async -> HTTPHealth { health }
}

private let server = Server(id: UUID(), name: "API", httpURL: "https://exemplo.com.br")

private func checker(status: Int? = nil, error: URLError.Code? = nil) -> HTTPHealthChecker {
    let session = StubURLProtocol.makeSession { request in
        if let error { throw URLError(error) }
        let url = try #require(request.url)
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: status ?? 200, httpVersion: "HTTP/1.1", headerFields: nil)
        )
        return (response, Data())
    }
    return HTTPHealthChecker(httpClient: session)
}

struct HTTPHealthCheckerTests {
    private let url = URL(filePath: "/").appending(path: "x")

    private func check(_ checker: HTTPHealthChecker) async -> HTTPHealth {
        await checker.check(URL(string: "https://exemplo.com.br") ?? url)
    }

    @Test func classifiesStatusAndTransportErrors() async {
        #expect(await check(checker(status: 204)).isUp)
        #expect(await check(checker(status: 302)).isUp)
        #expect(await check(checker(status: 503)) == .down(reason: "HTTP 503"))
        #expect(await check(checker(error: .timedOut)) == .down(reason: "tempo esgotado"))
        #expect(await check(checker(error: .cannotConnectToHost)) == .down(reason: "sem resposta"))
    }

    @Test(arguments: ["ftp://exemplo.com.br", "https://", "https://user:pass@exemplo.com.br", "texto"])
    func rejectsUnusableURL(_ text: String) {
        #expect(Server(id: UUID(), name: "x", httpURL: text).checkURL == nil)
    }
}

@MainActor
private func makeStore(health: HTTPHealth, history: ServerHistory = ServerHistory()) -> StatusStore {
    let settings = makeSettings(accounts: [])
    settings.servers = [server]
    return StatusStore(
        keychain: FakeKeychainStore([:]),
        vercel: FakeVercelClient(),
        github: FakeGitHubClient(),
        settings: settings,
        healthChecker: FakeHealthChecker(health: health),
        history: history
    )
}

@MainActor
struct ServerStoreTests {
    @Test func failingServerTurnsIconRedAndCounts() async {
        let store = makeStore(health: .down(reason: "HTTP 500"))
        await store.refresh()
        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: .now)

        #expect(store.status == .failed)
        #expect(model.failingServerCount == 1)
        #expect(!model.isUnconfigured)
        guard case let .rows(rows) = model.serverSection(matching: "") else {
            Issue.record("esperava linhas")
            return
        }
        #expect(rows.first?.detail == "HTTP 500")
    }

    @Test func healthyServerIsGreen() async {
        let store = makeStore(health: .up(code: 200, milliseconds: 90))
        await store.refresh()

        #expect(store.status == .ok)
        #expect(store.history.samples(for: server.id).map(\.milliseconds) == [90])
    }

    @Test func historyDropsSamplesOlderThanADay() {
        let history = ServerHistory()
        let now = Date()
        history.record([server.id: ServerSample(date: now.addingTimeInterval(-90_000), milliseconds: 1)], now: now)
        history.record([server.id: ServerSample(date: now, milliseconds: 2)], now: now)

        #expect(history.samples(for: server.id).map(\.milliseconds) == [2])
    }

    @Test func historySurvivesRestart() {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/history.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let now = Date()
        ServerHistory(fileURL: file).record([server.id: ServerSample(date: now, milliseconds: 7)], now: now)

        #expect(ServerHistory(fileURL: file).samples(for: server.id).map(\.milliseconds) == [7])
    }

    @Test func statsCountFailuresInAvailability() {
        let samples = [100, 300, nil, 200].map { ServerSample(date: .now, milliseconds: $0) }

        #expect(ServerStats(samples: samples)?.average == 200)
        #expect(ServerStats(samples: samples)?.availability == 75)
        #expect(ServerStats(samples: []) == nil)
    }
}

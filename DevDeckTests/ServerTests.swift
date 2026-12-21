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

private final class FakeSFTPChecker: SFTPHealthChecking, @unchecked Sendable {
    var health: SFTPHealth
    private(set) var knownHostKeys: [String?] = []

    init(_ health: SFTPHealth) {
        self.health = health
    }

    func check(_ settings: SSHEndpoint, secret: String, knownHostKey: String?) async -> SFTPHealth {
        knownHostKeys.append(knownHostKey)
        return health
    }
}

private let sftpServer = Server(
    id: UUID(),
    name: "Arquivos",
    httpURL: "",
    checksHTTP: false,
    sftp: SSHEndpoint(host: "exemplo.com.br", port: 22, user: "leitor")
)

@MainActor
struct SFTPStoreTests {
    private func makeStore(_ sftp: FakeSFTPChecker) -> StatusStore {
        let settings = makeSettings(accounts: [])
        settings.servers = [sftpServer]
        return StatusStore(
            keychain: FakeKeychainStore([.sftp(sftpServer.id): "senha-de-teste"]),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(),
            settings: settings,
            sftpChecker: sftp
        )
    }

    @Test func pinsHostKeyOnFirstSuccess() async {
        let sftp = FakeSFTPChecker(.connected(hostKey: "ssh-ed25519 AAAA"))
        let store = makeStore(sftp)
        await store.refresh()
        await store.refresh()

        #expect(sftp.knownHostKeys == [nil, "ssh-ed25519 AAAA"])
        #expect(store.status == .ok)
        #expect(store.history.samples(for: sftpServer.id).isEmpty)
    }

    @Test func refusedAuthSuspendsForFifteenMinutes() async {
        let sftp = FakeSFTPChecker(.authRefused)
        let store = makeStore(sftp)
        let start = Date()
        _ = await store.checkServers(now: start)
        let during = await store.checkServers(now: start.addingTimeInterval(899))
        _ = await store.checkServers(now: start.addingTimeInterval(901))

        #expect(sftp.knownHostKeys.count == 2)
        #expect(during.first?.sftp == .authRefused)
    }

    @Test func changedHostKeyTurnsIconRed() async {
        let store = makeStore(FakeSFTPChecker(.hostKeyChanged))
        await store.refresh()

        #expect(store.status == .failed)
        #expect(store.servers.first.map(ServerPresentation.detail) == "SFTP: chave do servidor mudou")
    }

    @Test func quickRefreshReusesRecentResult() async {
        let sftp = FakeSFTPChecker(.connected(hostKey: "k"))
        let store = makeStore(sftp)
        _ = await store.checkServers()
        _ = await store.checkServers(reusingWithin: 60)

        #expect(sftp.knownHostKeys.count == 1)
    }

    @Test func rebuildsPrivateKeyLineBreaks() {
        let body = String(repeating: "A", count: 150)
        let pasted = "-----BEGIN OPENSSH PRIVATE KEY----- \(body) -----END OPENSSH PRIVATE KEY-----"
        let lines = SSHSecret.normalizedKey(pasted).split(separator: "\n")

        #expect(SSHSecret.isPrivateKey(pasted))
        #expect(lines.map(\.count) == [35, 70, 70, 10, 33])
    }

    @Test func slowConnectionTimesOut() async {
        let health: Result<Int, SSHFailure> = await SSHSession.race(timeout: .milliseconds(20)) {
            try? await Task.sleep(for: .seconds(2))
            return .success(1)
        }

        #expect(health == .failure(.failed(reason: "tempo esgotado")))
    }
}

private final class FakeSSHRunner: SSHCommandRunning, @unchecked Sendable {
    var result: Result<[String?], SSHFailure>
    private(set) var commands: [[String]] = []

    init(_ result: Result<[String?], SSHFailure>) {
        self.result = result
    }

    func run(
        _ commands: [String],
        on endpoint: SSHEndpoint,
        secret: String,
        knownHostKey: String?
    ) async -> Result<SSHOutput, SSHFailure> {
        self.commands.append(commands)
        return result.map { SSHOutput(hostKey: "k", outputs: $0, milliseconds: 24) }
    }
}

private let runnerUnit = "actions.runner.org.no-1.service loaded active running GitHub Actions Runner"
private let stoppedUnit = "actions.runner.org.no-2.service loaded inactive dead GitHub Actions Runner"

private func sshServer(http: Bool = false, pattern: String = "actions.runner.*", prefix: String = "") -> Server {
    var ssh = SSHSettings()
    ssh.endpoint = SSHEndpoint(host: "exemplo.com.br", port: 22, user: "leitor")
    ssh.servicePattern = pattern
    ssh.commandPrefix = prefix
    return Server(id: UUID(), name: "Nó", httpURL: "https://exemplo.com.br", checksHTTP: http, ssh: ssh)
}

@MainActor
struct SSHStoreTests {
    private func makeStore(_ server: Server, _ runner: FakeSSHRunner) -> StatusStore {
        let settings = makeSettings(accounts: [])
        settings.servers = [server]
        return StatusStore(
            keychain: FakeKeychainStore([.ssh(server.id): "senha-de-teste"]),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(),
            settings: settings,
            healthChecker: FakeHealthChecker(),
            sshRunner: runner
        )
    }

    @Test func stoppedServiceTurnsIconRed() async {
        let store = makeStore(sshServer(), FakeSSHRunner(.success([runnerUnit + "\n" + stoppedUnit])))
        await store.refresh()

        #expect(store.status == .failed)
        #expect(store.servers.first.map(ServerPresentation.detail) == "SSH 24 ms · 1 de 2 runners ativos")
    }

    @Test(arguments: ["", "lixo qualquer"])
    func absentServiceTurnsIconRed(_ output: String) async {
        let store = makeStore(sshServer(), FakeSSHRunner(.success([output])))
        await store.refresh()

        #expect(store.status == .failed)
    }

    @Test func prefixGoesBeforeEveryCommand() async {
        let runner = FakeSSHRunner(.success([runnerUnit]))
        let store = makeStore(sshServer(prefix: "wsl.exe -d Distro"), runner)
        await store.refresh()

        #expect(store.status == .ok)
        #expect(runner.commands.first?.first?.hasPrefix("wsl.exe -d Distro systemctl ") == true)
    }

    @Test func metricsOnlyServerDoesNotConnectWhileCollapsed() async {
        let server = sshServer(http: true, pattern: "")
        let runner = FakeSSHRunner(.failure(.failed(reason: "sem resposta")))
        let store = makeStore(server, runner)
        await store.refresh()

        #expect(runner.commands.isEmpty)
        await store.toggleExpanded(.server(id: server.id))
        #expect(store.serverMetrics[server.id] == .unavailable)
        #expect(store.status == .ok)
    }

    @Test func refusedAuthStopsRetries() async {
        let runner = FakeSSHRunner(.failure(.authRefused))
        let store = makeStore(sshServer(), runner)
        let start = Date()
        _ = await store.checkServers(now: start)
        _ = await store.checkServers(now: start.addingTimeInterval(600))

        #expect(runner.commands.count == 1)
    }
}

struct ServerMetricsTests {
    @Test func readsDecimalGPUValues() {
        var outputs = [String?](repeating: nil, count: ServerMetrics.commands.count)
        outputs[5] = "44.40, 0"
        let metrics = ServerMetrics(outputs: outputs)
        #expect(metrics?.gpuTemperature == 44)
        #expect(metrics?.gpuUsage == 0)
    }

    @Test func readsEveryField() {
        let metrics = ServerMetrics(outputs: [
            "2.08 1.10 0.90 1/300 999", "8\n", "MemTotal: 1000 kB\nMemAvailable: 900 kB", "3060.5 1.0",
            "Filesystem 1024-blocks Used Available Capacity Mounted\n/dev/sda 200 20 180 10% /", "45, 7", ""
        ])

        #expect(metrics?.load == 2.08)
        #expect(metrics?.cpus == 8)
        #expect(metrics?.memoryUsedKB == 100)
        #expect(metrics?.diskUsedKB == 20)
        #expect(metrics?.uptimeSeconds == 3060.5)
        #expect(metrics?.gpuTemperature == 45)
        #expect(metrics?.failedServices == 0)
    }

    @Test func toleratesGarbageAndMissingGPU() {
        let metrics = ServerMetrics(outputs: ["x", "y", "z", "", "uma linha", nil, nil])

        #expect(metrics?.load == nil)
        #expect(metrics?.gpuUsage == nil)
        #expect(ServerMetrics(outputs: Array(repeating: nil, count: 7)) == nil)
    }

    @Test func rejectsPatternWithShellCharacters() {
        var ssh = SSHSettings()
        ssh.servicePattern = "a\"; reboot"

        #expect(!ssh.hasValidPattern)
    }
}

@MainActor
struct ConnectionTestTests {
    private func makeModel(_ runner: FakeSSHRunner) -> SettingsViewModel {
        SettingsViewModel(
            keychain: FakeKeychainStore([:]), settings: makeSettings(accounts: []),
            vercel: FakeVercelClient(), github: FakeGitHubClient(), sshRunner: runner, onSaved: {}
        )
    }

    private func fillSSH(_ model: SettingsViewModel) {
        model.addServer()
        model.selectedServerChecksHTTP = false
        model.selectedServerChecksSSH = true
        model.selectedSSHHost = "no.exemplo.ts.net"
        model.selectedSSHUser = "u"
    }

    @Test func movesTheSelectedServerAndStopsAtTheEnds() {
        let model = makeModel(FakeSSHRunner(.success([])))
        model.addServer()
        model.addServer()
        let ids = model.servers.map(\.id)
        model.moveSelectedServer(by: -1)
        #expect(model.servers.map(\.id) == ids.reversed())
        model.moveSelectedServer(by: -1)
        #expect(model.servers.map(\.id) == ids.reversed())
    }

    @Test func movingDownFromTheLoadedFirstServerKeepsTheSelection() {
        let model = makeModel(FakeSSHRunner(.success([])))
        for _ in 0..<2 { model.addServer() }
        let ids = model.servers.map(\.id)
        model.selectedServerID = nil
        model.moveSelectedServer(by: 1)
        #expect(model.servers.map(\.id) == [ids[1], ids[0]])
        #expect(model.selectedServer?.id == ids[0])
    }

    @Test func testsTheDraftWithoutSaving() async {
        let model = makeModel(FakeSSHRunner(.success([runnerUnit])))
        fillSSH(model)
        await model.testSelectedConnection()
        #expect(model.selectedConnectionTest == .failed("SSH: falta a chave"))
        model.selectedSSHSecret = "chave"
        #expect(model.selectedConnectionTest == nil)
        await model.testSelectedConnection()
        guard case .succeeded = model.selectedConnectionTest else {
            Issue.record("esperava sucesso")
            return
        }
        #expect(model.settings.servers.isEmpty)
    }

    @Test func rejectsAnIncompleteDraft() async {
        let model = makeModel(FakeSSHRunner(.success([runnerUnit])))
        fillSSH(model)
        model.selectedSSHHost = ""
        await model.testSelectedConnection()
        #expect(model.selectedConnectionTest == .failed("Preencha host, porta e usuário do SSH em Novo servidor."))
    }
}

@testable import DevDeck
import Foundation
import Testing

@Suite("Popover v3: estado, contadores, filtro e alfinete")
@MainActor
struct PopoverV3Tests {
    @Test("Ordem: falha, andamento, fila, ok")
    func order() {
        let states: [RowState] = [.ok, .queued, .neutral, .failed, .running]
        #expect(states.sorted() == [.failed, .running, .queued, .ok, .neutral])
    }

    @Test("Contador só do que pede atenção; vermelho com falha")
    func badge() {
        #expect(TabBadge([.ok, .neutral]) == nil)
        #expect(TabBadge([.running, .queued, .ok])?.count == 2)
        #expect(TabBadge([.running])?.failed == false)
        #expect(TabBadge([.running, .failed])?.failed == true)
    }

    @Test("Só limite de uso é passageiro")
    func noticeSeverity() {
        #expect(PopoverNotice("x", error: APIError.rateLimited(retryAfter: nil)).isTransient)
        #expect(!PopoverNotice("x", error: APIError.unauthorized).isTransient)
        #expect(PopoverNotice("x", error: APIError.unauthorized).isFixable)
        #expect(!PopoverNotice("x", error: APIError.serverError(statusCode: 503)).isFixable)
    }

    @Test("Comandos SSH: porta, prefixo e recusa de texto que viraria shell")
    func sshCommands() {
        var ssh = SSHSettings(endpoint: SSHEndpoint(host: "host.example", port: 2222, user: "dev"))
        #expect(ServerPresentation.sshCommand(ssh) == "ssh -p 2222 dev@host.example")
        #expect(ServerPresentation.logsCommand(ssh) == nil)
        ssh.servicePattern = "actions.runner.*"
        ssh.commandPrefix = "wsl.exe -d Ubuntu"
        #expect(ServerPresentation.logsCommand(ssh) == "ssh -p 2222 dev@host.example "
            + "'wsl.exe -d Ubuntu journalctl -u '\\''actions.runner.*'\\'' -n 200 --no-pager'")
        ssh.servicePattern = "a; rm"
        #expect(ServerPresentation.logsCommand(ssh) == nil)
        ssh.endpoint.host = "host;rm"
        #expect(ServerPresentation.sshCommand(ssh) == nil)
    }

    @Test("Alfinete persiste nos ajustes")
    func pinPersists() {
        let preferences = MemoryPreferences()
        let id = UUID()
        SettingsStore(preferences: preferences).pinnedServers = [id]
        #expect(SettingsStore(preferences: preferences).pinnedServers == [id])
    }

    @Test("CI dos PRs: estado, início, progresso e nó nulo")
    func ciStates() async throws {
        let body = """
        {"data":{"nodes":[null,
        {"id":"A","commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"PENDING","contexts":{"nodes":[
        {"status":"COMPLETED","startedAt":"2026-12-18T10:00:00Z"},
        {"status":"IN_PROGRESS","startedAt":"2026-12-18T10:01:00Z"}]}}}}]}},
        {"id":"B","commits":{"nodes":[{"commit":{"statusCheckRollup":null}}]}},
        {"id":"C","commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"FAILURE","contexts":{"nodes":[]}}}}]}}
        ]}}
        """
        let client = GitHubClient(apiClient: APIClient(httpClient: FixedHTTPClient(body: body)))
        let states = try await client.fetchCIStates(nodeIds: ["A", "B", "C"], token: "t")
        #expect(states.count == 2)
        #expect(states["C"]?.state == .failed)
        #expect(states["A"]?.state == .running)
        #expect(states["A"]?.progress == 0.5)
        #expect(states["A"]?.startedAt == ISO8601DateFormatter().date(from: "2026-12-18T10:01:00Z"))
    }
}

private struct FixedHTTPClient: HTTPClient {
    let body: String

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let url = request.url ?? URL(filePath: "/")
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        return (Data(body.utf8), response ?? URLResponse())
    }
}

@testable import DevDeck
import Foundation
import Testing

@Suite("GitHubClient: execuções de workflow")
struct GitHubClientWorkflowTests {
    private func makeClient(
        status: Int = 200,
        headers: [String: String] = [:],
        body: Data,
        onRequest: @escaping @Sendable (URLRequest) -> Void = { _ in }
    ) -> GitHubClient {
        let session = StubURLProtocol.makeSession { request in
            onRequest(request)
            let url = try #require(request.url)
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            )
            return (response, body)
        }
        return GitHubClient(apiClient: APIClient(httpClient: session))
    }

    @Test("Mantém só queued, waiting, pending e in_progress e mapeia os campos")
    func keepsOnlyInProgressRuns() async throws {
        let client = makeClient(
            headers: ["ETag": "\"abc\""],
            body: try FixtureLoader.load("github_workflow_runs")
        ) { request in
            #expect(request.url?.path == "/repos/acme/devdeck/actions/runs")
            #expect(request.url?.query == "per_page=20")
            #expect(request.value(forHTTPHeaderField: "If-None-Match") == nil)
        }

        let result = try await client.fetchWorkflowRuns(repository: "acme/devdeck", token: "t", etag: nil)

        guard case let .runs(runs, etag) = result else {
            Issue.record("esperava .runs")
            return
        }
        #expect(etag == "\"abc\"")
        #expect(runs.map(\.id) == [7001, 7002, 7004])
        #expect(runs.map(\.status) == [.inProgress, .queued, .waiting])
        let first = runs[0]
        #expect(first.workflow == "CI")
        #expect(first.repository == "acme/devdeck")
        #expect(first.branch == "feat/workflows")
        #expect(first.event == "pull_request")
        #expect(first.startedAt == Date(timeIntervalSince1970: 1_796_212_830))
        #expect(first.url == URL(string: "https://github.com/acme/devdeck/actions/runs/7001"))
        // Sem run_started_at: usa created_at. Sem nome/branch: valores padrão.
        #expect(runs[1].startedAt == Date(timeIntervalSince1970: 1_796_212_860))
        #expect(runs[2].workflow == "Workflow")
        #expect(runs[2].branch == "-")
    }

    @Test("Manda If-None-Match e 304 vira notModified")
    func notModifiedWithETag() async throws {
        let sent = CallLog()
        let client = makeClient(status: 304, body: Data()) { request in
            sent.record(request.value(forHTTPHeaderField: "If-None-Match") ?? "")
        }

        let result = try await client.fetchWorkflowRuns(repository: "acme/devdeck", token: "t", etag: "\"abc\"")

        guard case .notModified = result else {
            Issue.record("esperava .notModified")
            return
        }
        #expect(sent.count == 1)
    }

    @Test("Limite secundário (403 com mensagem) vira rateLimited")
    func secondaryRateLimit() async throws {
        let body = Data(#"{"message":"You have exceeded a secondary rate limit."}"#.utf8)
        let client = makeClient(status: 403, body: body)

        await #expect(throws: APIError.rateLimited(retryAfter: 60)) {
            _ = try await client.fetchWorkflowRuns(repository: "acme/devdeck", token: "t", etag: nil)
        }
    }

    @Test("html_url que não é https em execução em andamento é erro de decodificação")
    func rejectsInsecureURL() async throws {
        let body = Data(
            #"""
            {"workflow_runs":[{"id":1,"name":"CI","head_branch":"main","event":"push","status":"queued",
            "html_url":"http://evil.test/x","created_at":"2026-12-02T12:00:00Z"}]}
            """#.utf8
        )
        let client = makeClient(body: body)

        await #expect(throws: APIError.self) {
            _ = try await client.fetchWorkflowRuns(repository: "acme/devdeck", token: "t", etag: nil)
        }
    }
}

@testable import DevDeck
import Foundation
import Testing

/// Contrato das leituras da linha expandida (D06), com respostas gravadas em `Fixtures/`.
@Suite("Clientes da linha expandida")
struct LineDetailClientTests {
    private static func ok(_ url: URL) throws -> HTTPURLResponse {
        try #require(
            HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )
        )
    }

    @Test("Log de build: endpoint v3 com builds e limit, e eventos mapeados com createdAt e texto")
    func fetchesBuildEvents() async throws {
        let fixtureData = try FixtureLoader.load("vercel_build_events")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let queryItems = components.queryItems ?? []
            #expect(request.httpMethod == "GET")
            #expect(url.path == "/v3/deployments/dpl_002/events")
            #expect(queryItems.contains(URLQueryItem(name: "builds", value: "1")))
            #expect(queryItems.contains(URLQueryItem(name: "limit", value: "200")))
            #expect(queryItems.contains(URLQueryItem(name: "teamId", value: "team_acme")))
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-vercel-token")
            return (try Self.ok(url), fixtureData)
        }

        let client = VercelClient(apiClient: APIClient(httpClient: session))
        let events = try await client.fetchBuildEvents(
            deploymentId: "dpl_002",
            token: "test-vercel-token",
            teamId: "team_acme"
        )

        #expect(events.count == 6)
        #expect(events[2].text == "Running \"npm run build\"")
        #expect(events[2].createdAt == Date(timeIntervalSince1970: 1_764_600_029))
        #expect(BuildLogParser.stages(from: events)?.map(\.kind) == [.clone, .build, .deploy])
    }

    @Test("Deployment: buildingAt e ready viram datas do modelo")
    func mapsBuildTimes() async throws {
        let fixtureData = try FixtureLoader.load("vercel_deployments")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            return (try Self.ok(url), fixtureData)
        }

        let client = VercelClient(apiClient: APIClient(httpClient: session))
        let deployments = try await client.fetchDeployments(
            projectId: "prj_web_001",
            token: "test-vercel-token",
            teamId: nil,
            limit: 5
        )

        #expect(deployments[0].buildingAt == Date(timeIntervalSince1970: 1_764_600_010))
        #expect(deployments[0].readyAt == Date(timeIntervalSince1970: 1_764_600_100))
        #expect(deployments[1].buildingAt == nil)
        #expect(deployments[1].readyAt == nil)
    }

    @Test("Head sha do PR e check runs do commit a partir de fixtures")
    func fetchesHeadShaAndCheckRuns() async throws {
        let detailData = try FixtureLoader.load("github_pull_request_detail")
        let checksData = try FixtureLoader.load("github_check_runs")
        let sha = "9f2c1ab3e4d5f60718293a4b5c6d7e8f90a1b2c3"
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            switch url.path {
            case "/repos/acme/devdeck/pulls/21":
                return (try Self.ok(url), detailData)
            case "/repos/acme/devdeck/commits/\(sha)/check-runs":
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-github-token")
                return (try Self.ok(url), checksData)
            default:
                throw URLError(.badURL)
            }
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let headSha = try await client.fetchHeadSha(repository: "acme/devdeck", number: 21, token: "test-github-token")
        #expect(headSha == sha)

        let runs = try await client.fetchCheckRuns(repository: "acme/devdeck", sha: headSha, token: "test-github-token")
        #expect(runs.map(\.name) == ["conventions", "issue-link", "SwiftLint · Testes", "Vercel · Preview"])
        #expect(runs[0].status == .completed)
        #expect(runs[0].conclusion == .success)
        #expect(runs[0].startedAt == Date(timeIntervalSince1970: 1_796_133_600))
        #expect(runs[0].completedAt == Date(timeIntervalSince1970: 1_796_133_612))
        #expect(runs[2].status == .inProgress)
        #expect(runs[2].completedAt == nil)
        #expect(runs[3].status == .queued)
        #expect(runs[3].startedAt == nil)
    }
}

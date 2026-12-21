@testable import DevDeck
import Foundation
import Testing

@Suite("VercelClient")
struct VercelClientTests {
    @Test("Fetches account projects from recorded fixture")
    func fetchesProjects() async throws {
        let fixtureData = try FixtureLoader.load("vercel_projects")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let queryItems = components.queryItems ?? []
            #expect(request.httpMethod == "GET")
            #expect(url.path == "/v9/projects")
            #expect(queryItems.contains(URLQueryItem(name: "limit", value: "100")))
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-vercel-token")

            let response = try #require(
                HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            return (response, fixtureData)
        }

        let client = VercelClient(apiClient: APIClient(httpClient: session))
        let projects = try await client.fetchProjects(token: "test-vercel-token", teamId: nil)

        #expect(projects == [
            VercelProject(id: "prj_web_001", name: "acme-web"),
            VercelProject(id: "prj_docs_002", name: "acme-docs")
        ])
    }

    @Test("Fetches recent deployments by project from recorded fixture")
    func fetchesDeployments() async throws {
        let fixtureData = try FixtureLoader.load("vercel_deployments")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let queryItems = components.queryItems ?? []

            #expect(request.httpMethod == "GET")
            #expect(url.path == "/v6/deployments")
            #expect(queryItems.contains(URLQueryItem(name: "projectId", value: "prj_web_001")))
            #expect(queryItems.contains(URLQueryItem(name: "limit", value: "5")))
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-vercel-token")

            let response = try #require(
                HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            return (response, fixtureData)
        }

        let client = VercelClient(apiClient: APIClient(httpClient: session))
        let deployments = try await client.fetchDeployments(
            projectId: "prj_web_001",
            token: "test-vercel-token",
            teamId: nil,
            limit: 5
        )

        #expect(deployments.count == 3)

        let first = deployments[0]
        #expect(first.id == "dpl_001")
        #expect(first.projectId == "prj_web_001")
        #expect(first.projectName == "acme-web")
        #expect(first.state == .ready)
        #expect(first.branch == "main")
        #expect(first.createdAt == Date(timeIntervalSince1970: 1_764_600_000))
        #expect(first.url == URL(string: "https://vercel.com/acme/acme-web/abc123"))

        let second = deployments[1]
        #expect(second.id == "dpl_002")
        #expect(second.state == .error)
        #expect(second.branch == "feat/checkout")
        #expect(second.url == URL(string: "https://acme-web-def456.vercel.app"))
        #expect(second.commit?.message == "fix: corrige o total do carrinho")
        #expect(second.commit?.author == "Ana Souza")
        #expect(second.commit?.sha == "3a1f9c2")
        #expect(first.commit == nil)

        let third = deployments[2]
        #expect(third.id == "dpl_003")
        #expect(third.state == .building)
        #expect(third.branch == "—")
        #expect(third.url == URL(string: "https://acme-web-ghi789.vercel.app"))
    }

    @Test("Propagates HTTP errors from Vercel API")
    func propagatesHTTPErrors() async throws {
        for (statusCode, expected) in [
            (401, APIError.unauthorized),
            (403, APIError.forbidden),
            (429, APIError.rateLimited(retryAfter: nil)),
            (500, APIError.serverError(statusCode: 500))
        ] {
            let session = StubURLProtocol.makeSession { request in
                let url = try #require(request.url)
                let response = try #require(
                    HTTPURLResponse(
                        url: url,
                        statusCode: statusCode,
                        httpVersion: "HTTP/1.1",
                        headerFields: nil
                    )
                )
                return (response, Data())
            }

            let client = VercelClient(apiClient: APIClient(httpClient: session))
            await #expect(throws: expected) {
                _ = try await client.fetchProjects(token: "test-vercel-token", teamId: nil)
            }
        }
    }

    @Test("Lista times da conta a partir de fixture")
    func fetchesTeams() async throws {
        let fixtureData = try FixtureLoader.load("vercel_teams")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            #expect(url.path == "/v2/teams")
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
            )
            return (response, fixtureData)
        }

        let client = VercelClient(apiClient: APIClient(httpClient: session))
        let teams = try await client.fetchTeams(token: "test-vercel-token")

        #expect(teams == [VercelTeam(id: "team_empresa_001", name: "Time da empresa")])
    }

    @Test("teamId vai como query em projetos e deploys só quando há time escolhido")
    func teamIdOnlyWhenTeamIsChosen() async throws {
        let projectsData = try FixtureLoader.load("vercel_projects")
        let deploymentsData = try FixtureLoader.load("vercel_deployments")

        for teamId in [nil, "team_empresa_001"] as [String?] {
            let session = StubURLProtocol.makeSession { request in
                let url = try #require(request.url)
                let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
                let teamQuery = components.queryItems?.first { $0.name == "teamId" }?.value
                #expect(teamQuery == teamId)
                let response = try #require(
                    HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
                )
                return (response, url.path == "/v9/projects" ? projectsData : deploymentsData)
            }

            let client = VercelClient(apiClient: APIClient(httpClient: session))
            let projects = try await client.fetchProjects(token: "test-vercel-token", teamId: teamId)
            let deployments = try await client.fetchDeployments(
                projectId: projects[0].id,
                token: "test-vercel-token",
                teamId: teamId,
                limit: 5
            )
            #expect(deployments.isEmpty == false)
        }
    }
}

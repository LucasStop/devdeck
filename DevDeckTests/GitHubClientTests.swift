@testable import DevDeck
import Foundation
import Testing

@Suite("GitHubClient")
struct GitHubClientTests {
    @Test("Fetches authored and review-requested PRs without repo filter from recorded fixtures")
    func fetchesPullRequests() async throws {
        let session = try makeFixtureSession()
        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let pullRequests = try await client.fetchPullRequests(token: "test-github-token")

        #expect(pullRequests.count == 3)

        let first = pullRequests[0]
        #expect(first.id == 2001)
        #expect(first.number == 5)
        #expect(first.title == "chore(ci): enable strict swiftlint")
        #expect(first.repository == "acme/infra")
        #expect(first.author == "teammate")
        #expect(first.role == .reviewRequested)
        #expect(first.url == URL(string: "https://github.com/acme/infra/pull/5"))

        let second = pullRequests[1]
        #expect(second.id == 1001)
        #expect(second.number == 14)
        #expect(second.repository == "acme/devdeck")
        #expect(second.author == "octocat")
        #expect(second.role == .authored)

        let third = pullRequests[2]
        #expect(third.id == 1002)
        #expect(third.number == 88)
        #expect(third.repository == "acme/design-kit")
        #expect(third.role == .authored)
    }

    private func makeFixtureSession() throws -> URLSession {
        let authoredData = try FixtureLoader.load("github_prs_authored")
        let reviewData = try FixtureLoader.load("github_prs_review_requested")

        return StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let query = components.queryItems?.first { $0.name == "q" }?.value
            let perPage = components.queryItems?.first { $0.name == "per_page" }?.value

            #expect(request.httpMethod == "GET")
            #expect(url.path == "/search/issues")
            #expect(perPage == "100")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-github-token")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
            #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
            #expect(query?.contains("repo:") == false)

            let response = try #require(
                HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )

            switch query {
            case "is:pr is:open author:@me":
                return (response, authoredData)
            case "is:pr is:open review-requested:@me":
                return (response, reviewData)
            default:
                Issue.record("Unexpected GitHub search query: \(String(describing: query))")
                throw URLError(.badURL)
            }
        }
    }

    @Test("Propagates HTTP errors from GitHub API")
    func propagatesHTTPErrors() async throws {
        for (statusCode, expected) in [
            (401, APIError.unauthorized),
            (403, APIError.forbidden),
            (429, APIError.rateLimited(retryAfter: 60)),
            (502, APIError.serverError(statusCode: 502))
        ] {
            let headers = statusCode == 429 ? ["Retry-After": "60"] : nil
            let session = StubURLProtocol.makeSession { request in
                let url = try #require(request.url)
                let response = try #require(
                    HTTPURLResponse(
                        url: url,
                        statusCode: statusCode,
                        httpVersion: "HTTP/1.1",
                        headerFields: headers
                    )
                )
                return (response, Data())
            }

            let client = GitHubClient(apiClient: APIClient(httpClient: session))
            await #expect(throws: expected) {
                _ = try await client.fetchPullRequests(token: "test-github-token")
            }
        }
    }

    @Test("Deduplicates pull requests returned in both authored and review-requested searches")
    func deduplicatesOverlappingResults() async throws {
        let authoredData = try FixtureLoader.load("github_prs_authored")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let response = try #require(
                HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            return (response, authoredData)
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let pullRequests = try await client.fetchPullRequests(token: "test-github-token")
        #expect(pullRequests.count == 2)
        #expect(pullRequests.map(\.id) == [1001, 1002])
    }

    @Test("Lista repositórios paginando até a primeira página curta")
    func paginatesRepositories() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let page = Int(components.queryItems?.first { $0.name == "page" }?.value ?? "") ?? 0

            #expect(url.path == "/user/repos")
            #expect(components.queryItems?.contains(URLQueryItem(name: "per_page", value: "100")) == true)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-github-token")
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
            )
            return (response, Self.repositoriesJSON(count: page == 1 ? 100 : 3, page: page))
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let repositories = try await client.fetchRepositories(token: "test-github-token")

        #expect(repositories.count == 103)
        #expect(repositories.first == GitHubRepository(id: 1_000, fullName: "acme/repo-1-0"))
    }

    @Test("Para em 5 páginas mesmo que todas venham cheias")
    func stopsAtFivePages() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let page = Int(components.queryItems?.first { $0.name == "page" }?.value ?? "") ?? 0

            #expect(page <= 5)
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
            )
            return (response, Self.repositoriesJSON(count: 100, page: page))
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let repositories = try await client.fetchRepositories(token: "test-github-token")

        #expect(repositories.count == 500)
    }

    private static func repositoriesJSON(count: Int, page: Int) -> Data {
        let items = (0..<count).map { index in
            "{\"id\":\(page * 1_000 + index),\"full_name\":\"acme/repo-\(page)-\(index)\"}"
        }
        return Data("[\(items.joined(separator: ","))]".utf8)
    }

    @Test("Lista organizações do token com per_page=100 e autenticação")
    func fetchesOrganizations() async throws {
        let data = try FixtureLoader.load("github_orgs")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

            #expect(request.httpMethod == "GET")
            #expect(url.path == "/user/orgs")
            #expect(components.queryItems?.contains(URLQueryItem(name: "per_page", value: "100")) == true)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-github-token")
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
            )
            return (response, data)
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let organizations = try await client.fetchOrganizations(token: "test-github-token")

        #expect(organizations == [
            GitHubOrganization(id: 9001, login: "acme-labs"),
            GitHubOrganization(id: 9002, login: "acme-platform")
        ])
    }

    @Test("Busca PRs abertos de uma organização com uma query `org:` e papel de organização")
    func fetchesOrganizationPullRequestsWithOrgQuery() async throws {
        let data = try FixtureLoader.load("github_prs_authored")
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let query = components.queryItems?.first { $0.name == "q" }?.value

            #expect(url.path == "/search/issues")
            #expect(query == "is:pr is:open org:acme-labs")
            let response = try #require(
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
            )
            return (response, data)
        }

        let client = GitHubClient(apiClient: APIClient(httpClient: session))
        let pullRequests = try await client.fetchOrganizationPullRequests(
            login: "acme-labs",
            token: "test-github-token"
        )

        #expect(pullRequests.isEmpty == false)
        #expect(pullRequests.allSatisfy { $0.role == .organization })
    }
}

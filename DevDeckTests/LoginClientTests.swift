@testable import DevDeck
import Foundation
import Testing

/// Login da conta (D07): GET /user no GitHub e GET /v2/user na Vercel, usado para mostrar o nome da conta.
@Suite("Login das contas")
struct LoginClientTests {
    private static func response(_ url: URL, status: Int = 200) throws -> HTTPURLResponse {
        try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil))
    }

    @Test("GitHub: GET /user devolve o login")
    func githubLogin() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            #expect(request.httpMethod == "GET")
            #expect(url.path == "/user")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-github-token")
            return (try Self.response(url), Data(#"{"login":"lucas"}"#.utf8))
        }

        let login = try await GitHubClient(apiClient: APIClient(httpClient: session))
            .fetchLogin(token: "test-github-token")

        #expect(login == "lucas")
    }

    @Test("GitHub: login vazio na resposta é erro, não nome em branco")
    func githubEmptyLoginThrows() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            return (try Self.response(url), Data(#"{"login":""}"#.utf8))
        }
        let client = GitHubClient(apiClient: APIClient(httpClient: session))

        await #expect(throws: (any Error).self) {
            try await client.fetchLogin(token: "test-github-token")
        }
    }

    @Test("GitHub: token recusado (401) propaga o erro para mostrar token inválido")
    func githubUnauthorizedThrows() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            return (try Self.response(url, status: 401), Data("{}".utf8))
        }
        let client = GitHubClient(apiClient: APIClient(httpClient: session))

        await #expect(throws: APIError.self) {
            try await client.fetchLogin(token: "token-ruim")
        }
    }

    @Test("Vercel: GET /v2/user devolve o username")
    func vercelLogin() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            #expect(request.httpMethod == "GET")
            #expect(url.path == "/v2/user")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-vercel-token")
            return (try Self.response(url), Data(#"{"user":{"username":"lucas"}}"#.utf8))
        }

        let login = try await VercelClient(apiClient: APIClient(httpClient: session))
            .fetchLogin(token: "test-vercel-token")

        #expect(login == "lucas")
    }

    @Test("Vercel: resposta sem username é erro")
    func vercelEmptyUsernameThrows() async throws {
        let session = StubURLProtocol.makeSession { request in
            let url = try #require(request.url)
            return (try Self.response(url), Data(#"{"user":{"username":""}}"#.utf8))
        }
        let client = VercelClient(apiClient: APIClient(httpClient: session))

        await #expect(throws: (any Error).self) {
            try await client.fetchLogin(token: "test-vercel-token")
        }
    }
}

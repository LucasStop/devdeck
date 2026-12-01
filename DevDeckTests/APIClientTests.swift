@testable import DevDeck
import Foundation
import Testing

@Suite("APIClient")
struct APIClientTests {
    private struct SamplePayload: Decodable, Equatable, Sendable {
        let message: String
    }

    @Test("Decodes valid 200 JSON response")
    func decodesValidResponse() async throws {
        let url = try #require(URL(string: "https://example.test/ping"))
        let session = StubURLProtocol.makeSession { request in
            let response = try makeHTTPResponse(url: try #require(request.url), statusCode: 200)
            let data = Data(#"{"message":"ok"}"#.utf8)
            return (response, data)
        }

        let client = APIClient(httpClient: session)
        let payload: SamplePayload = try await client.send(URLRequest(url: url))
        #expect(payload == SamplePayload(message: "ok"))
    }

    @Test("Maps HTTP 401 to unauthorized")
    func mapsUnauthorized() async throws {
        let client = makeStatusClient(statusCode: 401)
        let url = try #require(URL(string: "https://example.test/secure"))

        await #expect(throws: APIError.unauthorized) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps HTTP 403 to forbidden")
    func mapsForbidden() async throws {
        let client = makeStatusClient(statusCode: 403)
        let url = try #require(URL(string: "https://example.test/forbidden"))

        await #expect(throws: APIError.forbidden) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps HTTP 403 with X-RateLimit-Remaining 0 to rateLimited")
    func mapsGitHubPrimaryRateLimitOn403() async throws {
        let client = makeStatusClient(
            statusCode: 403,
            headers: ["X-RateLimit-Remaining": "0", "Retry-After": "30"]
        )
        let url = try #require(URL(string: "https://example.test/gh-limited"))

        await #expect(throws: APIError.rateLimited(retryAfter: 30)) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Rethrows CancellationError when URLSession fails with URLError.cancelled")
    func rethrowsCancellationOnCancelledURLError() async throws {
        let url = try #require(URL(string: "https://example.test/cancel"))
        let session = StubURLProtocol.makeSession { _ in
            throw URLError(.cancelled)
        }
        let client = APIClient(httpClient: session)

        await #expect(throws: CancellationError.self) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps HTTP 429 with Retry-After header to rateLimited")
    func mapsRateLimitedWithRetryAfter() async throws {
        let client = makeStatusClient(statusCode: 429, headers: ["Retry-After": "45"])
        let url = try #require(URL(string: "https://example.test/limited"))

        await #expect(throws: APIError.rateLimited(retryAfter: 45)) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps HTTP 429 without Retry-After header to rateLimited(nil)")
    func mapsRateLimitedWithoutRetryAfter() async throws {
        let client = makeStatusClient(statusCode: 429)
        let url = try #require(URL(string: "https://example.test/limited"))

        await #expect(throws: APIError.rateLimited(retryAfter: nil)) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps HTTP 5xx to serverError")
    func mapsServerError() async throws {
        let client = makeStatusClient(statusCode: 503)
        let url = try #require(URL(string: "https://example.test/down"))

        await #expect(throws: APIError.serverError(statusCode: 503)) {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
        }
    }

    @Test("Maps malformed JSON to decodingFailed")
    func mapsDecodingFailure() async throws {
        let url = try #require(URL(string: "https://example.test/broken"))
        let session = StubURLProtocol.makeSession { request in
            let response = try makeHTTPResponse(url: try #require(request.url), statusCode: 200)
            return (response, Data("{not-json".utf8))
        }

        let client = APIClient(httpClient: session)
        do {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
            Issue.record("Expected decodingFailed error")
        } catch let error as APIError {
            if case .decodingFailed = error {
                #expect(Bool(true))
            } else {
                Issue.record("Unexpected APIError: \(error)")
            }
        }
    }

    @Test("Maps transport error to networkError")
    func mapsNetworkError() async throws {
        let url = try #require(URL(string: "https://example.test/offline"))
        let session = StubURLProtocol.makeSession { _ in
            throw URLError(.notConnectedToInternet)
        }

        let client = APIClient(httpClient: session)
        do {
            let _: SamplePayload = try await client.send(URLRequest(url: url))
            Issue.record("Expected networkError")
        } catch let error as APIError {
            if case .networkError = error {
                #expect(Bool(true))
            } else {
                Issue.record("Unexpected APIError: \(error)")
            }
        }
    }

    private func makeStatusClient(
        statusCode: Int,
        headers: [String: String] = [:]
    ) -> APIClient {
        let session = StubURLProtocol.makeSession { request in
            let response = try makeHTTPResponse(
                url: try #require(request.url),
                statusCode: statusCode,
                headers: headers
            )
            return (response, Data())
        }
        return APIClient(httpClient: session)
    }

    private func makeHTTPResponse(
        url: URL,
        statusCode: Int,
        headers: [String: String] = [:]
    ) throws -> HTTPURLResponse {
        try #require(
            HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: headers
            )
        )
    }
}

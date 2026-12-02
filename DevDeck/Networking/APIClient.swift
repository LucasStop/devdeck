import Foundation

protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {}

/// Resposta de uma requisição condicional: o servidor diz que nada mudou ou devolve o corpo com o novo ETag.
enum ConditionalResponse<Value: Sendable>: Sendable {
    case notModified
    case modified(Value, etag: String?)
}

struct APIClient: Sendable {
    private let httpClient: any HTTPClient

    init(httpClient: any HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    func send<T: Decodable & Sendable>(
        _ request: URLRequest,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> T {
        let (data, httpResponse) = try await perform(request)
        try validate(httpResponse, body: data)
        return try decode(data, with: decoder)
    }

    /// Requisição condicional (`If-None-Match` já no `request`): 304 vira `.notModified`, sem corpo para ler.
    func sendConditional<T: Decodable & Sendable>(
        _ request: URLRequest,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> ConditionalResponse<T> {
        let (data, httpResponse) = try await perform(request)
        if httpResponse.statusCode == 304 { return .notModified }
        try validate(httpResponse, body: data)
        return .modified(try decode(data, with: decoder), etag: httpResponse.value(forHTTPHeaderField: "ETag"))
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await httpClient.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        return (data, httpResponse)
    }

    private func decode<T: Decodable>(_ data: Data, with decoder: JSONDecoder) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decodingFailed(error.localizedDescription)
        }
    }

    private func validate(_ response: HTTPURLResponse, body: Data) throws {
        switch response.statusCode {
        case 200...299:
            return
        case 401:
            throw APIError.unauthorized
        case 403:
            if response.value(forHTTPHeaderField: "X-RateLimit-Remaining")?.trimmingCharacters(in: .whitespaces) == "0"
                || response.value(forHTTPHeaderField: "Retry-After") != nil {
                throw APIError.rateLimited(retryAfter: parseRetryAfter(from: response))
            }
            try classifyForbidden(response, body: body)
        case 429:
            throw APIError.rateLimited(retryAfter: parseRetryAfter(from: response))
        case 500...599:
            throw APIError.serverError(statusCode: response.statusCode)
        default:
            throw APIError.httpError(statusCode: response.statusCode)
        }
    }

    /// O 403 do GitHub vem com a causa no corpo: limite secundário e bloqueio de SSO ou política são 403 sem
    /// `Retry-After` nem `X-RateLimit-Remaining: 0`, então só o texto distingue "espere" de "sem permissão".
    private func classifyForbidden(_ response: HTTPURLResponse, body: Data) throws {
        let message = (try? JSONDecoder().decode(ErrorBody.self, from: body))?.message ?? ""
        let lowered = message.lowercased()
        if lowered.contains("rate limit") {
            throw APIError.rateLimited(retryAfter: parseRetryAfter(from: response) ?? Self.defaultRetryAfter)
        }
        let accessHints = ["saml", "single sign-on", "personal access token", "forbids"]
        if response.value(forHTTPHeaderField: "X-GitHub-SSO") != nil || accessHints.contains(where: lowered.contains) {
            throw APIError.accessDenied(reason: message)
        }
        throw APIError.forbidden
    }

    private struct ErrorBody: Decodable { let message: String? }

    private static let defaultRetryAfter: TimeInterval = 60

    private func parseRetryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        if let retryAfterHeader = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces),
           let seconds = TimeInterval(retryAfterHeader) {
            return max(0, seconds)
        }
        if let resetHeader = response.value(forHTTPHeaderField: "X-RateLimit-Reset")?
            .trimmingCharacters(in: .whitespaces),
           let resetEpoch = TimeInterval(resetHeader) {
            return max(0, resetEpoch - Date().timeIntervalSince1970)
        }
        return nil
    }
}

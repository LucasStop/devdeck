import Foundation

protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {}

struct APIClient: Sendable {
    private let httpClient: any HTTPClient

    init(httpClient: any HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    func send<T: Decodable & Sendable>(
        _ request: URLRequest,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> T {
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

        try validate(httpResponse)

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decodingFailed(error.localizedDescription)
        }
    }

    private func validate(_ response: HTTPURLResponse) throws {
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
            throw APIError.forbidden
        case 429:
            throw APIError.rateLimited(retryAfter: parseRetryAfter(from: response))
        case 500...599:
            throw APIError.serverError(statusCode: response.statusCode)
        default:
            throw APIError.httpError(statusCode: response.statusCode)
        }
    }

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

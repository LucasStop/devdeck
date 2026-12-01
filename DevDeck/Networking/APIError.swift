import Foundation

enum APIError: Error, Equatable, Sendable {
    case invalidURL
    case invalidResponse
    case unauthorized
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case serverError(statusCode: Int)
    case httpError(statusCode: Int)
    case decodingFailed(String)
    case networkError(String)
}

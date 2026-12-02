import Foundation

enum APIError: Error, Equatable, Sendable {
    case invalidURL
    case invalidResponse
    case unauthorized
    case forbidden
    /// 403 de permissão (SSO da organização, política de token): tentar de novo não resolve. Traz a mensagem do GitHub.
    case accessDenied(reason: String)
    case rateLimited(retryAfter: TimeInterval?)
    case serverError(statusCode: Int)
    case httpError(statusCode: Int)
    case decodingFailed(String)
    case networkError(String)
}

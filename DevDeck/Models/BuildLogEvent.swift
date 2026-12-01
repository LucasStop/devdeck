import Foundation

/// Linha do log de build (`GET /v3/deployments/{id}/events`). Só o que o parser de etapas usa.
struct BuildLogEvent: Equatable, Sendable {
    let createdAt: Date
    let text: String
}

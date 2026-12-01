import Foundation

enum PullRequestRole: String, Codable, Equatable, Hashable, Sendable {
    case authored
    case reviewRequested
}

/// Repositório acessível pelo token do GitHub. `fullName` é `owner/repo` e vira a chave de monitoramento.
struct GitHubRepository: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let fullName: String
}

struct PullRequest: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let number: Int
    let title: String
    let repository: String
    let author: String
    let role: PullRequestRole
    let updatedAt: Date
    let url: URL
}

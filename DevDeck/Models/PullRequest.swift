import Foundation

enum PullRequestRole: String, Codable, Equatable, Hashable, Sendable {
    case authored
    case reviewRequested
    /// PR aberto de uma organização marcada (todos os PRs abertos da org, sem papel do usuário).
    case organization
}

/// Repositório acessível pelo token do GitHub. `fullName` é `owner/repo` e vira a chave de monitoramento.
struct GitHubRepository: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let fullName: String
}

/// Organização do token do GitHub (`GET /user/orgs`). `login` é a chave de monitoramento.
struct GitHubOrganization: Equatable, Hashable, Identifiable, Sendable {
    let id: Int
    let login: String
}

/// Resumo dos checks do último commit de um PR.
struct CIStatus: Equatable, Sendable {
    let state: RowState
    var startedAt: Date?
    var progress: Double?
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
    /// Conta que trouxe o PR. Define o token da linha expandida (checks) e o rótulo no subtítulo.
    var accountId: UUID?
    /// ID GraphQL, para ler o CI de vários PRs numa chamada só.
    var nodeId: String?
    /// nil = sem checks ou não lido.
    var ci: RowState?
    /// Início do check mais antigo ainda em andamento, e fração de checks concluídos.
    var ciStartedAt: Date?
    var ciProgress: Double?
}

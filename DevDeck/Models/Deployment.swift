import Foundation

enum DeploymentState: String, Codable, Equatable, Hashable, Sendable {
    case queued = "QUEUED"
    case building = "BUILDING"
    case initializing = "INITIALIZING"
    case ready = "READY"
    case error = "ERROR"
    case canceled = "CANCELED"
    case unknown = "UNKNOWN"

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self).uppercased()
        self = DeploymentState(rawValue: rawValue) ?? .unknown
    }
}

struct VercelProject: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
}

/// Time da Vercel. Projetos e deploys são buscados no time escolhido em Ajustes (nil = conta pessoal).
struct VercelTeam: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
}

struct Deployment: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let projectId: String
    let projectName: String
    let state: DeploymentState
    let branch: String
    let createdAt: Date
    let url: URL
    /// Início do build (`buildingAt` da Vercel). nil enquanto está na fila ou se a API não informar.
    var buildingAt: Date?
    /// Fim do build com sucesso ou falha (`ready` da Vercel).
    var readyAt: Date?
    /// Conta que trouxe o deploy. Define o token da linha expandida (build log) e o rótulo no subtítulo.
    var accountId: UUID?
    /// Commit que gerou o deploy, quando a Vercel informa. Só enriquece a notificação de falha.
    var commit: CommitInfo?
}

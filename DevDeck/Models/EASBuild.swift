import Foundation

/// Projeto (app) do EAS. `account` é a conta da Expo dona dele, usada na URL do build.
struct EASProject: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let slug: String
    let account: String
}

enum EASBuildState: String, Equatable, Hashable, Sendable {
    case new = "NEW"
    case inQueue = "IN_QUEUE"
    case inProgress = "IN_PROGRESS"
    case pendingCancel = "PENDING_CANCEL"
    case errored = "ERRORED"
    case finished = "FINISHED"
    case canceled = "CANCELED"
    case unknown = "UNKNOWN"
}

struct EASBuild: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let project: EASProject
    /// Perfil do `eas.json`. nil em builds sem perfil.
    let profile: String?
    /// "IOS" ou "ANDROID".
    let platform: String
    let state: EASBuildState
    /// Branch ou tag do git, sem o prefixo `refs/heads/`.
    let branch: String?
    let createdAt: Date
    /// Commit do build e quem disparou, quando a Expo informa. Só enriquece a notificação de falha.
    var commit: CommitInfo?

    var url: URL {
        URL(string: "https://expo.dev/accounts")!
            .appending(path: project.account)
            .appending(path: "projects")
            .appending(path: project.slug)
            .appending(path: "builds")
            .appending(path: id)
    }
}

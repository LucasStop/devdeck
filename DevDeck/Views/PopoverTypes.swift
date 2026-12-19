import Foundation

enum DeploymentTone: Equatable, Sendable {
    case success
    case failure
    case progress
    case neutral
}

/// Estado do deploy como texto e glifo: a cor nunca é o único sinal.
enum DeploymentPresentation {
    static func label(for state: DeploymentState) -> String {
        switch state {
        case .ready: "Pronto"
        case .error: "Falhou no build"
        case .building, .initializing: "Construindo"
        case .queued: "Na fila"
        case .canceled: "Cancelado"
        case .unknown: "Estado desconhecido"
        }
    }

    static func symbolName(for state: DeploymentState) -> String {
        switch state {
        case .ready: "checkmark"
        case .error: "xmark"
        case .building, .initializing, .queued: "circle.lefthalf.filled"
        case .canceled: "minus"
        case .unknown: "questionmark"
        }
    }

    static func tone(for state: DeploymentState) -> DeploymentTone {
        switch state {
        case .ready: .success
        case .error: .failure
        case .building, .initializing, .queued: .progress
        case .canceled, .unknown: .neutral
        }
    }
}

enum RelativeTime {
    static func label(since date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "agora" }
        let minutes = seconds / 60
        if minutes < 60 { return "há \(minutes) min" }
        let hours = minutes / 60
        if hours < 24 { return "há \(hours) h" }
        let days = hours / 24
        return days == 1 ? "ontem" : "há \(days) d"
    }
}

/// Mensagem de erro de uma fonte. Sempre diz o que houve e o que fazer (DESIGN.md, estado de erro).
enum SourceFailureMessage {
    static func text(resource: String, tokenOwner: String, error: any Error) -> String {
        let head = statusCode(for: error).map { "Não deu para buscar \(resource) (\($0))." }
            ?? "Não deu para buscar \(resource)."
        return "\(head) \(tail(tokenOwner: tokenOwner, error: error))"
    }

    /// Texto de uma parte da busca que falhou enquanto as outras carregaram (ex.: uma organização).
    static func partialText(scope: String, error: any Error) -> String {
        let head = statusCode(for: error).map { "\(scope): não deu para buscar (\($0))." }
            ?? "\(scope): não deu para buscar."
        return "\(head) \(tail(tokenOwner: "do GitHub", error: error))"
    }

    /// Só o que ajuda: permissão e token pedem uma ação do usuário, o resto pede tempo.
    private static func tail(tokenOwner: String, error: any Error) -> String {
        switch error as? APIError {
        case .unauthorized?:
            return "O token \(tokenOwner) expirou ou foi revogado."
        case .accessDenied?:
            return "O token \(tokenOwner) não tem acesso (SSO ou política da organização). "
                + "Autorize o token na organização ou gere outro."
        case .rateLimited?:
            return "O limite de uso \(tokenOwner) foi atingido. O app tenta de novo sozinho."
        default:
            return "Tente de novo em instantes."
        }
    }

    private static func statusCode(for error: any Error) -> Int? {
        guard let apiError = error as? APIError else { return nil }
        switch apiError {
        case .unauthorized: return 401
        case .forbidden, .accessDenied: return 403
        case .rateLimited: return 429
        case let .serverError(statusCode: code): return code
        case let .httpError(statusCode: code): return code
        default: return nil
        }
    }
}

/// Aba do popover. A busca e a lista são de uma aba só.
enum PopoverTab: Hashable, CaseIterable, Sendable {
    case vercel
    case github
    case workflows
    case eas
    case servers

    var isGitHub: Bool { self == .github || self == .workflows }
}

enum SourceSection<Row: Equatable & Sendable>: Equatable, Sendable {
    case notConfigured
    case nothingMarked
    /// Primeira busca ainda em andamento (aba Workflows, que só busca ao abrir).
    case loading
    case failed(message: String)
    case empty
    case noMatch
    case rows([Row])
}

struct DeploymentRow: Identifiable, Equatable, Sendable {
    let id: String
    let projectName: String
    let branch: String
    let detail: String
    let symbolName: String
    let tone: DeploymentTone
    let timeLabel: String
    let url: URL
    var state = RowState.neutral
    /// Fração do build em andamento contra a média do projeto. nil = sem barra.
    var progress: Double?
}

struct PullRequestRow: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let repository: String
    let detail: String
    let timeLabel: String
    let url: URL
    var state = RowState.neutral
    var progress: Double?
}

/// Aviso de conta acima da lista: passageiro (amarelo) ou que pede ação (vermelho, com "Corrigir conta").
struct PopoverNotice: Equatable, Sendable {
    let text: String
    let isTransient: Bool
    /// O erro se resolve nos Ajustes (token ou acesso); os outros só pedem tempo.
    let isFixable: Bool

    init(_ text: String, error: (any Error)? = nil) {
        self.text = text
        let apiError = error as? APIError
        if case .rateLimited? = apiError { isTransient = true } else { isTransient = false }
        switch apiError {
        case .unauthorized?, .accessDenied?, .forbidden?: isFixable = true
        default: isFixable = false
        }
    }
}

/// Contador de aba: só o que pede atenção.
struct TabBadge: Equatable, Sendable {
    let count: Int
    let failed: Bool

    init?(_ states: [RowState]) {
        let attention = states.filter(\.needsAttention)
        guard !attention.isEmpty else { return nil }
        count = attention.count
        failed = attention.contains(.failed)
    }
}

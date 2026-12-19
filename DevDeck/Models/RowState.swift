/// Estado de uma linha do popover, na ordem em que aparece: o que pede atenção primeiro.
enum RowState: Int, Codable, Comparable, Hashable, Sendable {
    case failed
    case running
    case queued
    case ok
    case neutral

    static func < (lhs: RowState, rhs: RowState) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Conta no contador da aba e passa no filtro "Só alertas".
    var needsAttention: Bool { self < .ok }

    /// Glifo distinto por estado: a cor nunca é o único sinal.
    var symbolName: String {
        switch self {
        case .failed: "xmark"
        case .running: "circle.lefthalf.filled"
        case .queued: "circle"
        case .ok: "checkmark"
        case .neutral: "minus"
        }
    }

    var label: String {
        switch self {
        case .failed: "CI falhou"
        case .running: "CI rodando"
        case .queued: "na fila"
        case .ok, .neutral: ""
        }
    }

    init(_ state: DeploymentState) {
        switch state {
        case .error: self = .failed
        case .building, .initializing: self = .running
        case .queued: self = .queued
        case .ready: self = .ok
        case .canceled, .unknown: self = .neutral
        }
    }

    init(_ state: EASBuildState) {
        switch state {
        case .errored: self = .failed
        case .inProgress: self = .running
        case .new, .inQueue: self = .queued
        case .finished: self = .ok
        case .pendingCancel, .canceled, .unknown: self = .neutral
        }
    }
}

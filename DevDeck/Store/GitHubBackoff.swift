import Foundation

/// Espera da busca de PRs depois de um limite de taxa do GitHub. O limite secundário não é consultável e
/// chamar durante o bloqueio o estende, então: `Retry-After` quando houver, senão 1, 2, 4... até 10 min.
struct GitHubBackoff {
    static let base: TimeInterval = 60
    static let cap: TimeInterval = 600

    /// Até quando a busca fica parada. `nil`: livre.
    private(set) var until: Date?
    /// Quantos limites seguidos já ocorreram.
    private var step = 0

    /// `step` é quantos limites seguidos já ocorreram antes deste (0 no primeiro).
    static func delay(step: Int, retryAfter: TimeInterval?) -> TimeInterval {
        max(retryAfter ?? 0, min(cap, base * pow(2, Double(step))))
    }

    var isActive: Bool { until.map { $0 > Date() } == true }

    /// Segundos que faltam, 0 se livre.
    var remaining: TimeInterval { max(0, until?.timeIntervalSinceNow ?? 0) }

    /// Limite de taxa em qualquer erro arma (dobrando a cada limite seguido); uma busca limpa zera.
    mutating func record(errors: [any Error]) {
        let limits = errors.compactMap { error -> TimeInterval?? in
            if case let .rateLimited(retryAfter)? = error as? APIError { return .some(retryAfter) }
            return nil
        }
        guard !limits.isEmpty else {
            step = 0
            until = nil
            return
        }
        until = Date().addingTimeInterval(Self.delay(step: step, retryAfter: limits.compactMap { $0 }.max()))
        step += 1
    }
}

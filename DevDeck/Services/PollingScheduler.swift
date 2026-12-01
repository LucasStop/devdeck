import Foundation

@MainActor
final class PollingScheduler {
    nonisolated static let defaultInterval: Duration = .seconds(60)

    private var interval: Duration
    private let clock: any Clock<Duration>
    private let action: @MainActor @Sendable () async -> Void
    private var task: Task<Void, Never>?

    init(
        interval: Duration = PollingScheduler.defaultInterval,
        clock: any Clock<Duration> = ContinuousClock(),
        action: @escaping @MainActor @Sendable () async -> Void
    ) {
        self.interval = interval
        self.clock = clock
        self.action = action
    }

    /// Dispara a ação já e depois a cada intervalo. Chamar de novo reinicia o ciclo.
    func start() {
        task?.cancel()
        let interval = interval
        let clock = clock
        let action = action
        task = Task { @MainActor in
            while !Task.isCancelled {
                await action()
                try? await clock.sleep(for: interval)
            }
        }
    }

    /// Troca o intervalo. Se já estiver rodando, reinicia o ciclo: a ação roda agora e segue no novo intervalo.
    func setInterval(_ newInterval: Duration) {
        interval = newInterval
        if task != nil { start() }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}

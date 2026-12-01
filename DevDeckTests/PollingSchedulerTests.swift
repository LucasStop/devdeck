@testable import DevDeck
import Foundation
import Testing

@Suite("PollingScheduler")
struct PollingSchedulerTests {
    @Test("Padrão de atualização é 60 s")
    func defaultIntervalIsSixtySeconds() {
        #expect(PollingScheduler.defaultInterval == .seconds(60))
    }

    @Test("Chama a ação ao iniciar e a cada intervalo injetado", .timeLimit(.minutes(1)))
    @MainActor
    func callsActionOnEachInterval() async {
        let (ticks, continuation) = AsyncStream.makeStream(of: Void.self)
        let scheduler = PollingScheduler(interval: .milliseconds(1)) {
            continuation.yield()
        }

        scheduler.start()
        var received = 0
        for await _ in ticks {
            received += 1
            if received == 3 { break }
        }
        scheduler.stop()

        #expect(received == 3)
    }

    @Test("Trocar o intervalo reinicia o ciclo: a ação roda de novo e segue no novo intervalo", .timeLimit(.minutes(1)))
    @MainActor
    func changingIntervalRestartsCycle() async {
        let (ticks, continuation) = AsyncStream.makeStream(of: Void.self)
        let scheduler = PollingScheduler(interval: .seconds(3600)) {
            continuation.yield()
        }

        scheduler.start()
        scheduler.setInterval(.milliseconds(1))
        var received = 0
        for await _ in ticks {
            received += 1
            if received == 3 { break }
        }
        scheduler.stop()

        #expect(received == 3)
    }
}

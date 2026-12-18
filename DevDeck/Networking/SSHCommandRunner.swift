import Citadel
import Foundation

struct SSHOutput: Equatable, Sendable {
    let hostKey: String
    /// Uma entrada por comando; nil = o comando falhou.
    let outputs: [String?]
    let milliseconds: Int
}

protocol SSHCommandRunning: Sendable {
    func run(
        _ commands: [String],
        on endpoint: SSHEndpoint,
        secret: String,
        knownHostKey: String?
    ) async -> Result<SSHOutput, SSHFailure>
}

struct SSHCommandRunner: SSHCommandRunning {
    var timeout: Duration = .seconds(20)

    func run(
        _ commands: [String],
        on endpoint: SSHEndpoint,
        secret: String,
        knownHostKey: String?
    ) async -> Result<SSHOutput, SSHFailure> {
        let start = ContinuousClock.now
        let result = await SSHSession.run(
            endpoint,
            secret: secret,
            knownHostKey: knownHostKey,
            timeout: timeout
        ) { client in
            let elapsed = (ContinuousClock.now - start).components
            var outputs: [String?] = []
            for command in commands {
                let buffer = try? await client.executeCommand(command)
                outputs.append(buffer.map { String(buffer: $0) })
            }
            let milliseconds = Int(elapsed.seconds) * 1_000 + Int(elapsed.attoseconds / 1_000_000_000_000_000)
            return (outputs: outputs, milliseconds: milliseconds)
        }
        return result.map {
            SSHOutput(hostKey: $0.hostKey, outputs: $0.value.outputs, milliseconds: $0.value.milliseconds)
        }
    }
}

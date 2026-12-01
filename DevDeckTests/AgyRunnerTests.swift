@testable import DevDeck
import Foundation
import Testing

@Suite("AgyRunner")
struct AgyRunnerTests {
    @Test("Executa script fake enviando prompt por stdin e argumentos corretos")
    func runsFakeScriptWithStdinAndArguments() async throws {
        let script = try makeFakeScript(body: """
            stdin_content=$(cat)
            printf "ARGS:%s\\nSTDIN:%s" "$*" "$stdin_content"
            printf "diagnostico" >&2
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)
        let result = try await runner.run(
            prompt: "responda apenas OK",
            model: "gemini-4-hydrogen-low",
            timeout: .seconds(5)
        )

        #expect(result.exitCode == 0)
        #expect(result.stdout == "ARGS:-p responda apenas OK --model gemini-4-hydrogen-low\nSTDIN:responda apenas OK")
        #expect(result.stderr == "diagnostico")
    }

    @Test("Lê stdout e stderr volumosos concorrentemente sem deadlock", .timeLimit(.minutes(1)))
    func readsLargeStdoutAndStderrWithoutDeadlock() async throws {
        let script = try makeFakeScript(body: """
            cat >/dev/null
            python3 -c 'import sys; sys.stdout.write("A" * 131072); sys.stderr.write("B" * 131072)'
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)
        let result = try await runner.run(prompt: "teste volume", timeout: .seconds(10))

        #expect(result.exitCode == 0)
        #expect(result.stdout.count == 131_072)
        #expect(result.stderr.count == 131_072)
    }

    @Test("Retorna erro tipado de autenticação quando CLI indica ausência de sessão")
    func detectsAuthenticationErrorOnNonZeroExit() async throws {
        let script = try makeFakeScript(body: """
            cat >/dev/null
            echo "Authentication required. Please visit the URL to log in." >&2
            exit 1
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)

        do {
            _ = try await runner.run(prompt: "oi", timeout: .seconds(5))
            Issue.record("Esperava AgyRunnerError.notAuthenticated")
        } catch let error as AgyRunnerError {
            guard case .notAuthenticated(let detail) = error else {
                Issue.record("Erro inesperado: \(error)")
                return
            }
            #expect(detail.contains("Authentication required"))
        }
    }

    @Test("Classifica timeout durante espera de login interativo como notAuthenticated")
    func detectsAuthenticationErrorWhenLoginHangsUntilTimeout() async throws {
        let script = try makeFakeScript(body: """
            echo "Authentication required. Waiting for authentication (timeout 60s)..." >&2
            sleep 30
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)

        do {
            _ = try await runner.run(prompt: "oi", timeout: .milliseconds(300))
            Issue.record("Esperava AgyRunnerError.notAuthenticated")
        } catch let error as AgyRunnerError {
            guard case .notAuthenticated(let detail) = error else {
                Issue.record("Erro inesperado: \(error)")
                return
            }
            #expect(detail.contains("Authentication required"))
        }
    }

    @Test("Retorna nonZeroExit com código, stdout e stderr em erro genérico")
    func returnsNonZeroExitForGenericFailure() async throws {
        let script = try makeFakeScript(body: """
            cat >/dev/null
            printf "parcial"
            printf "falha inesperada" >&2
            exit 42
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)

        do {
            _ = try await runner.run(prompt: "oi", timeout: .seconds(5))
            Issue.record("Esperava AgyRunnerError.nonZeroExit")
        } catch let error as AgyRunnerError {
            #expect(error == .nonZeroExit(code: 42, stdout: "parcial", stderr: "falha inesperada"))
        }
    }

    @Test("Retorna binaryNotFound quando o executável não existe")
    func throwsBinaryNotFoundForMissingExecutable() async throws {
        let missingPath = "/tmp/devdeck-nonexistent-agy-\(UUID().uuidString)"
        let runner = AgyRunner(executablePath: missingPath)

        do {
            _ = try await runner.run(prompt: "oi", timeout: .seconds(5))
            Issue.record("Esperava AgyRunnerError.binaryNotFound")
        } catch let error as AgyRunnerError {
            #expect(error == .binaryNotFound(missingPath))
        }
    }

    @Test("Encerra o processo e lança timedOut ao exceder o limite", .timeLimit(.minutes(1)))
    func throwsTimedOutAndTerminatesProcess() async throws {
        let script = try makeFakeScript(body: """
            sleep 30
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)
        let timeout: Duration = .milliseconds(250)

        do {
            _ = try await runner.run(prompt: "oi", timeout: timeout)
            Issue.record("Esperava AgyRunnerError.timedOut")
        } catch let error as AgyRunnerError {
            #expect(error == .timedOut(timeout))
        }
    }

    @Test("Encerra o processo e lança cancelled quando a Task é cancelada", .timeLimit(.minutes(1)))
    func throwsCancelledWhenTaskIsCancelled() async throws {
        let script = try makeFakeScript(body: """
            sleep 30
            """)
        defer { cleanup(script) }

        let runner = AgyRunner(executablePath: script.path)
        let task = Task {
            try await runner.run(prompt: "oi", timeout: .seconds(30))
        }

        try await Task.sleep(for: .milliseconds(150))
        task.cancel()

        do {
            _ = try await task.value
            Issue.record("Esperava AgyRunnerError.cancelled")
        } catch let error as AgyRunnerError {
            #expect(error == .cancelled)
        }
    }

    private func makeFakeScript(body: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("devdeck-agy-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let scriptURL = dir.appendingPathComponent("fake-agy")
        let content = "#!/bin/sh\n\(body)\n"
        try content.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: scriptURL.path
        )
        return scriptURL
    }

    private func cleanup(_ scriptURL: URL) {
        let dir = scriptURL.deletingLastPathComponent()
        try? FileManager.default.removeItem(at: dir)
    }
}

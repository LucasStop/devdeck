import Darwin
import Foundation

struct AgyRunResult: Equatable, Sendable {
    let stdout: String
    let stderr: String
    let exitCode: Int32
}

enum AgyRunnerError: Error, Equatable, Sendable {
    case binaryNotFound(String)
    case notAuthenticated(String)
    case nonZeroExit(code: Int32, stdout: String, stderr: String)
    case timedOut(Duration)
    case cancelled
    case launchFailed(String)
}

protocol AgyRunning: Sendable {
    func run(prompt: String, model: String?, timeout: Duration) async throws -> AgyRunResult
}

extension AgyRunning {
    func run(
        prompt: String,
        model: String? = nil,
        timeout: Duration = AgyRunner.defaultTimeout
    ) async throws -> AgyRunResult {
        try await run(prompt: prompt, model: model, timeout: timeout)
    }
}

/// Executa `agy -p` via `Process` com stdin em `Pipe`, leitura assíncrona de stdout/stderr,
/// timeout, cancelamento e classificação de erros de binário e autenticação.
struct AgyRunner: AgyRunning {
    static let defaultTimeout: Duration = .seconds(60)
    static let defaultSearchPaths: [String] = [
        "/opt/homebrew/bin/agy",
        "/usr/local/bin/agy"
    ]

    private static let authErrorMarkers: [String] = [
        "authentication required",
        "waiting for authentication",
        "not logged in",
        "not authenticated",
        "unauthenticated",
        "login required",
        "please log in",
        "please login",
        "agy login",
        "no active session",
        "session expired",
        "invalid_grant",
        "invalid credentials"
    ]

    private let executablePath: String?
    private let environment: [String: String]?

    init(
        executablePath: String? = nil,
        environment: [String: String]? = nil
    ) {
        self.executablePath = executablePath
        self.environment = environment
    }

    func run(
        prompt: String,
        model: String? = nil,
        timeout: Duration = AgyRunner.defaultTimeout
    ) async throws -> AgyRunResult {
        if Task.isCancelled {
            throw AgyRunnerError.cancelled
        }

        let resolvedPath = try resolveExecutablePath()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: resolvedPath)
        process.arguments = makeArguments(prompt: prompt, model: model)
        process.environment = makeEnvironment()

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let lifecycle = ProcessLifecycle(process: process)
        process.terminationHandler = { terminated in
            lifecycle.markTerminated(status: terminated.terminationStatus)
        }

        do {
            try process.run()
        } catch {
            closePipesAfterFailure(stdin: stdinPipe, stdout: stdoutPipe, stderr: stderrPipe)
            throw AgyRunnerError.launchFailed(error.localizedDescription)
        }

        try? stdinPipe.fileHandleForReading.close()
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()

        writeStdinAsync(prompt: prompt, handle: stdinPipe.fileHandleForWriting)

        async let stdoutData = readAllAsync(from: stdoutPipe.fileHandleForReading)
        async let stderrData = readAllAsync(from: stderrPipe.fileHandleForReading)

        let timeoutTask = Task {
            try await Task.sleep(for: timeout)
            lifecycle.handleTimeout()
        }

        let exitCode = await withTaskCancellationHandler {
            await lifecycle.waitForExit()
        } onCancel: {
            lifecycle.handleCancellation()
        }

        timeoutTask.cancel()

        let (stdoutRaw, stderrRaw) = await (stdoutData, stderrData)
        let stdout = String(bytes: stdoutRaw, encoding: .utf8) ?? ""
        let stderr = String(bytes: stderrRaw, encoding: .utf8) ?? ""

        return try interpretResult(
            exitCode: exitCode,
            stdout: stdout,
            stderr: stderr,
            lifecycle: lifecycle,
            timeout: timeout
        )
    }

    private func resolveExecutablePath() throws -> String {
        let fileManager = FileManager.default
        if let explicitPath = executablePath {
            if fileManager.isExecutableFile(atPath: explicitPath) {
                return explicitPath
            }
            throw AgyRunnerError.binaryNotFound(explicitPath)
        }

        let env = environment ?? ProcessInfo.processInfo.environment
        let pathEntries = (env["PATH"] ?? "")
            .split(separator: ":")
            .map { "\($0)/agy" }

        let candidates = pathEntries + Self.defaultSearchPaths
        if let found = candidates.first(where: { fileManager.isExecutableFile(atPath: $0) }) {
            return found
        }
        throw AgyRunnerError.binaryNotFound("agy")
    }

    private func makeArguments(prompt: String, model: String?) -> [String] {
        var args = ["-p", prompt]
        if let model, !model.isEmpty {
            args.append(contentsOf: ["--model", model])
        }
        return args
    }

    private func makeEnvironment() -> [String: String] {
        var env = environment ?? ProcessInfo.processInfo.environment
        let extraPaths = ["/opt/homebrew/bin", "/usr/local/bin"]
        let currentPath = env["PATH"] ?? ""
        var components = currentPath.isEmpty ? [] : currentPath.split(separator: ":").map(String.init)
        for path in extraPaths where !components.contains(path) {
            components.append(path)
        }
        env["PATH"] = components.joined(separator: ":")
        return env
    }

    private func closePipesAfterFailure(stdin: Pipe, stdout: Pipe, stderr: Pipe) {
        try? stdin.fileHandleForReading.close()
        try? stdin.fileHandleForWriting.close()
        try? stdout.fileHandleForReading.close()
        try? stdout.fileHandleForWriting.close()
        try? stderr.fileHandleForReading.close()
        try? stderr.fileHandleForWriting.close()
    }

    private func writeStdinAsync(prompt: String, handle: FileHandle) {
        let handleBox = UncheckedSendable(value: handle)
        let payload = Data(prompt.utf8)
        DispatchQueue.global(qos: .userInitiated).async {
            let fileHandle = handleBox.value
            _ = fcntl(fileHandle.fileDescriptor, F_SETNOSIGPIPE, 1)
            if !payload.isEmpty {
                try? fileHandle.write(contentsOf: payload)
            }
            try? fileHandle.close()
        }
    }

    private func readAllAsync(from handle: FileHandle) async -> Data {
        let handleBox = UncheckedSendable(value: handle)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let fileHandle = handleBox.value
                let data = (try? fileHandle.readToEnd()) ?? Data()
                try? fileHandle.close()
                continuation.resume(returning: data)
            }
        }
    }

    private func interpretResult(
        exitCode: Int32,
        stdout: String,
        stderr: String,
        lifecycle: ProcessLifecycle,
        timeout: Duration
    ) throws -> AgyRunResult {
        if lifecycle.wasCancelled {
            throw AgyRunnerError.cancelled
        }

        if lifecycle.didTimeOut {
            if Self.isAuthenticationError(stdout: stdout, stderr: stderr) {
                throw AgyRunnerError.notAuthenticated(Self.errorDetail(stdout: stdout, stderr: stderr))
            }
            throw AgyRunnerError.timedOut(timeout)
        }

        if exitCode != 0 {
            if Self.isAuthenticationError(stdout: stdout, stderr: stderr) {
                throw AgyRunnerError.notAuthenticated(Self.errorDetail(stdout: stdout, stderr: stderr))
            }
            throw AgyRunnerError.nonZeroExit(code: exitCode, stdout: stdout, stderr: stderr)
        }

        return AgyRunResult(stdout: stdout, stderr: stderr, exitCode: exitCode)
    }

    static func isAuthenticationError(stdout: String, stderr: String) -> Bool {
        let combined = "\(stderr)\n\(stdout)".lowercased()
        return authErrorMarkers.contains { combined.contains($0) }
    }

    private static func errorDetail(stdout: String, stderr: String) -> String {
        let trimmedStderr = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedStderr.isEmpty {
            return trimmedStderr
        }
        return stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
}

private final class ProcessLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private var completedExitCode: Int32?
    private var exitContinuation: CheckedContinuation<Int32, Never>?
    private var _didTimeOut = false
    private var _wasCancelled = false

    init(process: Process) {
        self.process = process
    }

    var didTimeOut: Bool {
        lock.withLock { _didTimeOut }
    }

    var wasCancelled: Bool {
        lock.withLock { _wasCancelled }
    }

    func markTerminated(status: Int32) {
        let continuation: CheckedContinuation<Int32, Never>? = lock.withLock {
            completedExitCode = status
            let pending = exitContinuation
            exitContinuation = nil
            return pending
        }
        continuation?.resume(returning: status)
    }

    func waitForExit() async -> Int32 {
        await withCheckedContinuation { continuation in
            let existingStatus: Int32? = lock.withLock {
                if let completedExitCode {
                    return completedExitCode
                }
                exitContinuation = continuation
                return nil
            }
            if let existingStatus {
                continuation.resume(returning: existingStatus)
            }
        }
    }

    func handleTimeout() {
        let shouldTerminate = lock.withLock { () -> Bool in
            guard completedExitCode == nil, !_wasCancelled else { return false }
            _didTimeOut = true
            return true
        }
        if shouldTerminate {
            terminateProcess()
        }
    }

    func handleCancellation() {
        let shouldTerminate = lock.withLock { () -> Bool in
            guard completedExitCode == nil else { return false }
            _wasCancelled = true
            return true
        }
        if shouldTerminate {
            terminateProcess()
        }
    }

    private func terminateProcess() {
        guard process.isRunning else { return }
        let pid = process.processIdentifier
        process.terminate()
        let processBox = UncheckedSendable(value: process)
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(200)) {
            if processBox.value.isRunning, pid > 0 {
                kill(pid, SIGKILL)
            }
        }
    }
}

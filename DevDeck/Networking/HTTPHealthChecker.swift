import Foundation

protocol HTTPHealthChecking: Sendable {
    func check(_ url: URL) async -> HTTPHealth
}

/// GET simples: 2xx ou 3xx é no ar. O redirecionamento não é seguido, para medir o próprio endereço.
struct HTTPHealthChecker: HTTPHealthChecking {
    private let httpClient: any HTTPClient

    init(httpClient: any HTTPClient = NoRedirectHTTPClient()) {
        self.httpClient = httpClient
    }

    func check(_ url: URL) async -> HTTPHealth {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"
        let start = ContinuousClock.now
        do {
            let (_, response) = try await httpClient.data(for: request)
            let elapsed = (ContinuousClock.now - start).components
            let milliseconds = Int(elapsed.seconds) * 1_000 + Int(elapsed.attoseconds / 1_000_000_000_000_000)
            guard let code = (response as? HTTPURLResponse)?.statusCode else {
                return .down(reason: "resposta inválida")
            }
            return (200..<400).contains(code)
                ? .up(code: code, milliseconds: milliseconds)
                : .down(reason: "HTTP \(code)")
        } catch let error as URLError where error.code == .timedOut {
            return .down(reason: "tempo esgotado")
        } catch {
            return .down(reason: "sem resposta")
        }
    }
}

struct NoRedirectHTTPClient: HTTPClient {
    private static let session = URLSession(configuration: .ephemeral)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await Self.session.data(for: request, delegate: NoRedirectDelegate())
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}

import Foundation

final class StubURLProtocol: URLProtocol {
    typealias RequestHandler = @Sendable (URLRequest) throws -> (URLResponse, Data)

    private static let sessionHeader = "X-DevDeck-Test-Session"
    private static let registry = HandlerRegistry()

    static func makeSession(handler: @escaping RequestHandler) -> URLSession {
        let sessionID = UUID().uuidString
        registry.set(handler, for: sessionID)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [sessionHeader: sessionID]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool {
        request.value(forHTTPHeaderField: sessionHeader) != nil
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard
            let sessionID = request.value(forHTTPHeaderField: Self.sessionHeader),
            let handler = Self.registry.handler(for: sessionID)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class HandlerRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [String: StubURLProtocol.RequestHandler] = [:]

    func set(_ handler: @escaping StubURLProtocol.RequestHandler, for key: String) {
        lock.lock()
        handlers[key] = handler
        lock.unlock()
    }

    func handler(for key: String) -> StubURLProtocol.RequestHandler? {
        lock.lock()
        defer { lock.unlock() }
        return handlers[key]
    }
}

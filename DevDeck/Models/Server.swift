import Foundation

/// Servidor acompanhado na aba Servidores (US-09). Senhas e chaves nunca entram aqui.
struct Server: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var httpURL: String
    /// nil = verifica (cadastros anteriores ao SFTP).
    var checksHTTP: Bool?
    /// nil = SFTP desligado.
    var sftp: SSHEndpoint?
    /// nil = SSH desligado.
    var ssh: SSHSettings?

    var usesHTTP: Bool { checksHTTP ?? true }

    /// URL pronta para a checagem. nil se não for http(s), sem host ou com usuário e senha embutidos.
    var checkURL: URL? {
        let text = httpURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()),
              url.host() != nil, url.user() == nil, url.password() == nil else { return nil }
        return url
    }
}

enum HTTPHealth: Equatable, Sendable {
    case up(code: Int, milliseconds: Int)
    /// `reason` é o texto da linha ("HTTP 503", "tempo esgotado").
    case down(reason: String)

    var isUp: Bool {
        if case .up = self { return true }
        return false
    }

    var milliseconds: Int? {
        if case let .up(_, value) = self { return value }
        return nil
    }
}

struct SSHSettings: Codable, Equatable, Hashable, Sendable {
    var endpoint = SSHEndpoint.empty
    /// Vai antes de cada comando (ex.: `wsl.exe -d <distro>`).
    var commandPrefix = ""
    /// Padrão de nome do systemd. Vazio = nenhum serviço vigiado.
    var servicePattern = ""
    var readsMetrics = true

    var hasValidPattern: Bool {
        servicePattern.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "@._*-".contains($0)) }
    }
}

struct SSHEndpoint: Codable, Equatable, Hashable, Sendable {
    var host: String
    var port: Int
    var user: String

    static let empty = SSHEndpoint(host: "", port: 22, user: "")

    var isComplete: Bool { !host.isEmpty && !user.isEmpty && (1...65_535).contains(port) }
}

enum SFTPHealth: Equatable, Sendable {
    /// `hostKey` é a chave pública do servidor, fixada no primeiro uso.
    case connected(hostKey: String)
    case authRefused
    case hostKeyChanged
    case failed(reason: String)

    var isUp: Bool {
        if case .connected = self { return true }
        return false
    }

    /// Texto da linha.
    var label: String {
        switch self {
        case .connected: "SFTP conectado"
        case .authRefused: "SFTP: autenticação recusada"
        case .hostKeyChanged: "SFTP: chave do servidor mudou"
        case let .failed(reason): "SFTP: \(reason)"
        }
    }
}

/// Recusa e troca de chave à parte: a primeira suspende as tentativas.
enum SSHFailure: Error, Equatable, Sendable {
    case authRefused
    case hostKeyChanged
    case failed(reason: String)

    var label: String {
        switch self {
        case .authRefused: "autenticação recusada"
        case .hostKeyChanged: "chave do servidor mudou"
        case let .failed(reason): reason
        }
    }
}

struct ServiceState: Equatable, Sendable {
    let unit: String
    let isActive: Bool
}

enum SSHHealth: Equatable, Sendable {
    case reachable(milliseconds: Int, services: [ServiceState])
    case down(SSHFailure)
}

/// nil em uma checagem = desligada. `ssh` só vem em servidor só SSH ou com serviço vigiado.
struct ServerStatus: Equatable, Identifiable, Sendable {
    let server: Server
    let http: HTTPHealth?
    let sftp: SFTPHealth?
    var ssh: SSHHealth?
    var id: UUID { server.id }
    var isUp: Bool { http?.isUp != false && sftp?.isUp != false && isSSHUp }

    private var isSSHUp: Bool {
        switch ssh {
        case nil: true
        case .down: false
        case let .reachable(_, services):
            // Vigiado e ausente também é falha.
            server.ssh?.servicePattern.isEmpty != false || (!services.isEmpty && services.allSatisfy(\.isActive))
        }
    }
}

struct ServerSample: Codable, Equatable, Sendable {
    let date: Date
    /// nil = falhou.
    let milliseconds: Int?
}

/// Resumo das amostras das últimas 24 h.
struct ServerStats: Equatable, Sendable {
    let minimum: Int
    let average: Int
    let maximum: Int
    /// De 0 a 100.
    let availability: Double

    /// nil sem nenhuma resposta no período.
    init?(samples: [ServerSample]) {
        let times = samples.compactMap(\.milliseconds)
        guard let minimum = times.min(), let maximum = times.max() else { return nil }
        self.minimum = minimum
        self.maximum = maximum
        average = times.reduce(0, +) / times.count
        availability = Double(times.count) * 100 / Double(samples.count)
    }
}

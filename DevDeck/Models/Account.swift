import Foundation

/// Serviço cujas contas o DevDeck monitora. Cada serviço tem a própria lista de contas.
enum AccountService: String, Codable, CaseIterable, Hashable, Sendable {
    case github
    case vercel
    case eas

    /// Sujeito das frases de aviso.
    var articleName: String {
        switch self {
        case .github: "O GitHub"
        case .vercel: "A Vercel"
        case .eas: "A Expo"
        }
    }
}

/// Conta de um serviço (pessoal, da empresa). O token fica no Keychain, na chave `keychainAccount`.
struct Account: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let service: AccountService
    /// Rótulo livre ("Pessoal", "Trabalho"). Aparece no subtítulo das linhas quando há 2+ contas no serviço.
    var label: String
    /// Login ou username, preenchido quando o token é validado. nil = ainda não validado.
    var login: String?
    /// Só a Expo precisa: GitHub e Vercel têm foto pública pelo login.
    var photoURL: String?

    var avatarURL: URL? {
        guard let login else { return nil }
        switch service {
        case .github:
            return URL(string: "https://github.com")?.appending(path: "\(login).png")
                .appending(queryItems: [URLQueryItem(name: "size", value: "64")])
        case .vercel:
            return URL(string: "https://vercel.com/api/www/avatar/")?.appending(queryItems: [
                URLQueryItem(name: "u", value: login), URLQueryItem(name: "s", value: "64")
            ])
        case .eas:
            return photoURL.flatMap(EASClient.httpsURL).flatMap(URL.init(string:))
        }
    }

    /// Nome da conta nas telas: o login quando já é conhecido, senão o rótulo.
    var displayName: String { login ?? label }

    var keychainAccount: KeychainAccount {
        KeychainAccount.token(for: self)
    }
}

/// O que uma conta monitora. GitHub usa `repositories` e `organizations`; Vercel usa `teamId` e `projectIds`.
/// EAS usa `projectIds`.
/// Tudo vazio por padrão: nada marcado não busca nada.
struct AccountSelection: Codable, Equatable, Sendable {
    /// Time da Vercel. nil = conta pessoal.
    var teamId: String?
    var projectIds: Set<String>
    /// `owner/repo`.
    var repositories: Set<String>
    /// Logins de organizações.
    var organizations: Set<String>

    init(
        teamId: String? = nil,
        projectIds: Set<String> = [],
        repositories: Set<String> = [],
        organizations: Set<String> = []
    ) {
        self.teamId = teamId
        self.projectIds = projectIds
        self.repositories = repositories
        self.organizations = organizations
    }

    var isEmpty: Bool {
        teamId == nil && projectIds.isEmpty && repositories.isEmpty && organizations.isEmpty
    }
}

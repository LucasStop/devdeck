import Foundation

/// Commit de um deploy ou build: o que a API informar (qualquer campo pode faltar).
struct CommitInfo: Codable, Equatable, Hashable, Sendable {
    var message: String?
    var author: String?
    var sha: String?

    /// nil quando a API não trouxe nada útil: a notificação cai no texto sem commit.
    init?(message: String?, author: String?, sha: String?) {
        let clean = { (text: String?) -> String? in
            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed?.isEmpty == false ? trimmed : nil
        }
        self.message = clean(message)?.components(separatedBy: .newlines).first
        self.author = clean(author)
        self.sha = clean(sha).map { String($0.prefix(7)) }
        if self.message == nil, self.author == nil, self.sha == nil { return nil }
    }

    /// "mensagem (3a1f9c2)", só com o que existir.
    var summary: String? {
        switch (message, sha) {
        case let (message?, sha?): "\(message) (\(sha))"
        case let (message?, nil): message
        case let (nil, sha?): sha
        default: nil
        }
    }
}

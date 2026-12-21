import Foundation

/// Projeto cujos avisos de falha estão silenciados. `key` identifica o projeto no serviço
/// ("vercel:<id>", "eas:<id>"); `name` é só o texto da lista em Ajustes.
struct MutedProject: Codable, Equatable, Hashable, Identifiable, Sendable {
    let key: String
    let name: String

    var id: String { key }

    static func vercel(id: String, name: String) -> MutedProject {
        MutedProject(key: "vercel:\(id)", name: "\(name) (Vercel)")
    }

    static func eas(id: String, name: String) -> MutedProject {
        MutedProject(key: "eas:\(id)", name: "\(name) (EAS)")
    }
}

import Foundation

/// Etapas finas do build, na ordem do fluxo. Títulos vêm do protótipo D06.
enum BuildStageKind: Int, CaseIterable, Sendable {
    case clone
    case build
    case deploy
    case checks

    var title: String {
        switch self {
        case .clone: "Clonando e instalando"
        case .build: "Build"
        case .deploy: "Deploy"
        case .checks: "Verificações"
        }
    }
}

struct BuildStage: Equatable, Sendable {
    let kind: BuildStageKind
    let startedAt: Date
}

/// Lê o log de build e devolve quando cada etapa fina começou. Função pura, sem rede.
enum BuildLogParser {
    /// Nil quando nenhum marcador conhecido aparece: quem chama mostra só as etapas base, sem erro.
    /// ponytail: marcadores por texto do log (substring); marcador novo da Vercel cai no fallback até ser adicionado aqui.
    static func stages(from events: [BuildLogEvent]) -> [BuildStage]? {
        var firstSeen: [BuildStageKind: Date] = [:]
        for event in events.sorted(by: { $0.createdAt < $1.createdAt }) {
            guard let kind = kind(for: event.text), firstSeen[kind] == nil else { continue }
            firstSeen[kind] = event.createdAt
        }
        guard !firstSeen.isEmpty else { return nil }
        return BuildStageKind.allCases.compactMap { kind in
            firstSeen[kind].map { BuildStage(kind: kind, startedAt: $0) }
        }
    }

    static func kind(for text: String) -> BuildStageKind? {
        let line = text.trimmingCharacters(in: .whitespaces).lowercased()
        if line.hasPrefix("cloning")
            || line.hasPrefix("installing dependencies")
            || line.contains("running \"install\"") {
            return .clone
        }
        if line.hasPrefix("build completed") || (line.contains("running") && line.contains("build")) {
            return .build
        }
        // "Uploading build cache" sai no fim do build; só "Deploying outputs" marca o início do deploy.
        if line.hasPrefix("deploying outputs") {
            return .deploy
        }
        if line.contains("running checks") {
            return .checks
        }
        return nil
    }
}

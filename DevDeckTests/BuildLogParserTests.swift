@testable import DevDeck
import Foundation
import Testing

@Suite("BuildLogParser")
struct BuildLogParserTests {
    private static func event(_ text: String, at seconds: TimeInterval) -> BuildLogEvent {
        BuildLogEvent(createdAt: Date(timeIntervalSince1970: seconds), text: text)
    }

    @Test("Marcadores conhecidos viram etapas na ordem do fluxo, na primeira ocorrência")
    func stagesFromKnownMarkers() {
        let events = [
            Self.event("Cloning github.com/acme/acme-web (Branch: feat/checkout)", at: 1_000),
            Self.event("Installing dependencies...", at: 1_008),
            Self.event("Running \"npm run build\"", at: 1_029),
            Self.event("Build Completed in /vercel/output [30s]", at: 1_074),
            Self.event("Deploying outputs...", at: 1_080)
        ]

        #expect(BuildLogParser.stages(from: events) == [
            BuildStage(kind: .clone, startedAt: Date(timeIntervalSince1970: 1_000)),
            BuildStage(kind: .build, startedAt: Date(timeIntervalSince1970: 1_029)),
            BuildStage(kind: .deploy, startedAt: Date(timeIntervalSince1970: 1_080))
        ])
    }

    @Test("Marcador desconhecido é ignorado sem apagar as etapas reconhecidas")
    func unknownMarkersAreIgnored() {
        let events = [
            Self.event("Something new from Vercel", at: 1_000),
            Self.event("Running checks", at: 1_050)
        ]

        #expect(BuildLogParser.stages(from: events) == [
            BuildStage(kind: .checks, startedAt: Date(timeIntervalSince1970: 1_050))
        ])
    }

    @Test("Sem nenhum marcador conhecido devolve nil, para cair nas etapas base")
    func noKnownMarkerReturnsNil() {
        #expect(BuildLogParser.stages(from: []) == nil)
        #expect(BuildLogParser.stages(from: [Self.event("hello", at: 1)]) == nil)
    }

    @Test("Reconhece as variações de texto do log de instalação, build e deploy")
    func markerVariants() {
        #expect(BuildLogParser.kind(for: "Running \"install\" command: `npm install`") == .clone)
        #expect(BuildLogParser.kind(for: "Running \"vercel build\"") == .build)
        #expect(BuildLogParser.kind(for: "Deploying outputs...") == .deploy)
        #expect(BuildLogParser.kind(for: "Running checks") == .checks)
        // Upload de cache acontece no fim do build: não pode marcar o início do deploy.
        #expect(BuildLogParser.kind(for: "Uploading build cache [12.3 MB]") == nil)
    }
}

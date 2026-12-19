import Foundation

struct BuildRow: Identifiable, Equatable, Sendable {
    let id: String
    let projectName: String
    let detail: String
    let symbolName: String
    let tone: DeploymentTone
    let timeLabel: String
    let url: URL
    var state = RowState.neutral
}

/// Estado do build como texto e glifo: a cor nunca é o único sinal.
enum EASPresentation {
    static func label(for state: EASBuildState) -> String {
        switch state {
        case .finished: "pronto"
        case .errored: "falhou"
        case .inProgress: "compilando"
        case .new, .inQueue: "na fila"
        case .pendingCancel: "cancelando"
        case .canceled: "cancelado"
        case .unknown: "estado desconhecido"
        }
    }

    static func symbolName(for state: EASBuildState) -> String {
        switch state {
        case .finished: "checkmark"
        case .errored: "xmark"
        case .inProgress, .new, .inQueue: "circle.lefthalf.filled"
        case .pendingCancel, .canceled: "minus"
        case .unknown: "questionmark"
        }
    }

    static func tone(for state: EASBuildState) -> DeploymentTone {
        switch state {
        case .finished: .success
        case .errored: .failure
        case .inProgress, .new, .inQueue: .progress
        case .pendingCancel, .canceled, .unknown: .neutral
        }
    }

    static func platform(_ raw: String) -> String {
        switch raw {
        case "IOS": "iOS"
        case "ANDROID": "Android"
        default: raw
        }
    }
}

extension PopoverViewModel {
    var buildCount: Int { latestBuilds.count }

    /// Uma linha por projeto, perfil e plataforma, como o ícone enxerga; mais novo primeiro.
    var latestBuilds: [EASBuild] {
        StatusStore.latestPerTarget(store.builds)
            .sorted { (RowState($0.state), $1.createdAt) < (RowState($1.state), $0.createdAt) }
    }

    func buildSection(matching query: String) -> SourceSection<BuildRow> {
        if store.buildsOutcome.isNotConfigured { return .notConfigured }
        if store.markedBuildProjectCount == 0 { return .nothingMarked }
        if store.buildAccounts.allSatisfy({ $0.outcome.isFailed }) {
            return .failed(message: failureMessages(
                store.buildAccounts,
                service: .eas,
                resource: "os builds",
                tokenOwner: "da Expo"
            ).map(\.text).joined(separator: "\n"))
        }
        let branches = Dictionary(uniqueKeysWithValues: latestBuilds.map { ($0.id, $0.branch ?? "") })
        return Self.section(
            alerts(latestBuilds, { RowState($0.state) }).map(buildRow),
            query: query,
            fields: { [$0.projectName, $0.detail, branches[$0.id] ?? ""] }
        )
    }

    func buildWarnings() -> [PopoverNotice] {
        guard !store.buildAccounts.allSatisfy({ $0.outcome.isFailed }) else { return [] }
        return failureMessages(store.buildAccounts, service: .eas, resource: "os builds", tokenOwner: "da Expo")
    }

    private func buildRow(_ build: EASBuild) -> BuildRow {
        let parts = [
            build.project.slug,
            build.profile,
            EASPresentation.platform(build.platform),
            EASPresentation.label(for: build.state)
        ]
        return BuildRow(
            id: build.id,
            projectName: build.project.name,
            detail: parts.compactMap(\.self).joined(separator: " · "),
            symbolName: EASPresentation.symbolName(for: build.state),
            tone: EASPresentation.tone(for: build.state),
            timeLabel: RelativeTime.label(since: build.createdAt, now: now),
            url: build.url,
            state: RowState(build.state)
        )
    }
}

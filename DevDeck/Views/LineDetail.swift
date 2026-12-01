import Foundation

/// Estado de uma etapa na linha expandida. Cor e glifo sempre juntos (nunca só cor).
enum StepState: Equatable, Sendable {
    case done
    case running
    case failed
    case pending
}

/// Etapa de uma linha expandida: estágio do build (Vercel) ou check run (GitHub).
struct StageStep: Equatable, Sendable {
    let title: String
    let state: StepState
    /// Texto mostrado à direita ("1m 13s", "na fila"). nil quando não há.
    let durationText: String?
    /// Segundos usados para a barra proporcional. nil quando não se sabe.
    let duration: TimeInterval?

    var tone: DeploymentTone {
        switch state {
        case .done: .success
        case .running: .progress
        case .failed: .failure
        case .pending: .neutral
        }
    }

    var symbolName: String {
        switch state {
        case .done: "checkmark.circle.fill"
        case .running: "circle.lefthalf.filled"
        case .failed: "xmark.circle.fill"
        case .pending: "circle.dashed"
        }
    }

    /// Largura relativa de cada etapa na barra. Etapa pendente ou sem duração recebe a média das conhecidas.
    static func weights(for steps: [StageStep]) -> [Double] {
        let known = steps.compactMap { $0.state == .pending ? nil : $0.duration }.filter { $0 > 0 }
        let fallback = known.isEmpty ? 1 : known.reduce(0, +) / Double(known.count)
        return steps.map { step in
            guard step.state != .pending, let duration = step.duration else { return fallback }
            return duration
        }
    }
}

/// Conteúdo da área expandida: resumo em uma linha e as etapas.
struct LineDetail: Equatable, Sendable {
    let headline: String
    let steps: [StageStep]
}

/// Formato de duração do protótipo: "8 s", "1m 42s", "3m 05s", "1h 02m".
enum DurationText {
    static func format(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        if total < 60 { return "\(total) s" }
        let minutes = total / 60
        let seconds = total % 60
        if minutes < 60 {
            return "\(minutes)m \(String(format: "%02d", seconds))s"
        }
        return "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m"
    }
}

/// Linha do tempo de um deploy. Etapa base por timestamps; etapas finas substituem o Build quando o log foi lido.
enum DeploymentTimeline {
    static func make(
        deployment: Deployment,
        fineStages: [BuildStage]?,
        averageDuration: TimeInterval?,
        now: Date
    ) -> LineDetail {
        let middle = fineStages.map { fineSteps($0, deployment: deployment, now: now) }
            ?? [buildStep(deployment, now: now)]
        let steps = [queueStep(deployment, now: now)] + middle + [terminalStep(deployment.state)]
        return LineDetail(
            headline: headline(deployment, averageDuration: averageDuration, now: now),
            steps: steps
        )
    }

    /// Média de (created até ready) dos deploys prontos do mesmo projeto já carregados. nil se não há nenhum.
    static func averageReadyDuration(projectId: String, in deployments: [Deployment]) -> TimeInterval? {
        let durations = deployments.compactMap { deployment -> TimeInterval? in
            guard deployment.projectId == projectId,
                  deployment.state == .ready,
                  let readyAt = deployment.readyAt else {
                return nil
            }
            return readyAt.timeIntervalSince(deployment.createdAt)
        }
        guard !durations.isEmpty else { return nil }
        return durations.reduce(0, +) / Double(durations.count)
    }

    private static func headline(_ deployment: Deployment, averageDuration: TimeInterval?, now: Date) -> String {
        let elapsed = now.timeIntervalSince(deployment.createdAt)
        let total = deployment.readyAt.map { DurationText.format($0.timeIntervalSince(deployment.createdAt)) }
        let text = switch deployment.state {
        case .queued: "Na fila há \(DurationText.format(elapsed))"
        case .building, .initializing: "Construindo há \(DurationText.format(elapsed))"
        case .ready: total.map { "Pronto em \($0)" } ?? "Pronto"
        case .error: total.map { "Falhou após \($0)" } ?? "Falhou"
        case .canceled: "Cancelado"
        case .unknown: "Estado desconhecido"
        }
        guard let averageDuration else { return text }
        return "\(text) · média \(DurationText.format(averageDuration))"
    }

    private static func isInProgress(_ state: DeploymentState) -> Bool {
        state == .queued || state == .building || state == .initializing
    }

    private static func queueStep(_ deployment: Deployment, now: Date) -> StageStep {
        if deployment.state == .queued {
            let duration = now.timeIntervalSince(deployment.createdAt)
            return StageStep(
                title: "Na fila",
                state: .running,
                durationText: DurationText.format(duration),
                duration: duration
            )
        }
        let duration = deployment.buildingAt.map { $0.timeIntervalSince(deployment.createdAt) }
        return StageStep(
            title: "Na fila",
            state: .done,
            durationText: duration.map(DurationText.format),
            duration: duration
        )
    }

    /// Build como uma etapa só, usada quando não há leitura do log.
    private static func buildStep(_ deployment: Deployment, now: Date) -> StageStep {
        let running = isInProgress(deployment.state) && deployment.state != .queued
        let start = deployment.buildingAt ?? (running ? deployment.createdAt : nil)
        let duration: TimeInterval?
        if running {
            duration = now.timeIntervalSince(start ?? now)
        } else {
            duration = start.flatMap { begin in deployment.readyAt.map { $0.timeIntervalSince(begin) } }
        }
        let state: StepState = switch deployment.state {
        case .building, .initializing: .running
        case .ready: .done
        case .error: .failed
        case .queued, .canceled, .unknown: .pending
        }
        return StageStep(
            title: "Build",
            state: state,
            durationText: duration.map(DurationText.format),
            duration: duration
        )
    }

    /// Etapas finas lidas do log. Etapa sem marcador fica pendente; a última iniciada é a atual ou a que falhou.
    private static func fineSteps(_ stages: [BuildStage], deployment: Deployment, now: Date) -> [StageStep] {
        let inProgress = isInProgress(deployment.state)
        return BuildStageKind.allCases.map { kind in
            guard let stage = stages.first(where: { $0.kind == kind }) else {
                return StageStep(title: kind.title, state: .pending, durationText: nil, duration: nil)
            }
            let isLast = stages.last?.kind == kind
            let end = stages.first { $0.kind.rawValue > kind.rawValue }?.startedAt ?? deployment.readyAt
            let isCurrent = isLast && inProgress
            let duration = end.map { $0.timeIntervalSince(stage.startedAt) }
                ?? (isCurrent ? now.timeIntervalSince(stage.startedAt) : nil)
            let failed = isLast && deployment.state == .error
            let state: StepState = isCurrent ? .running : (failed ? .failed : .done)
            return StageStep(
                title: kind.title,
                state: state,
                durationText: duration.map(DurationText.format),
                duration: duration
            )
        }
    }

    private static func terminalStep(_ state: DeploymentState) -> StageStep {
        switch state {
        case .ready: StageStep(title: "Pronto", state: .done, durationText: nil, duration: nil)
        case .error: StageStep(title: "Falhou", state: .failed, durationText: nil, duration: nil)
        case .canceled: StageStep(title: "Cancelado", state: .pending, durationText: nil, duration: nil)
        default: StageStep(title: "Pronto", state: .pending, durationText: nil, duration: nil)
        }
    }
}

/// Resumo dos checks de um commit (D06 do GitHub).
enum ChecksSummary {
    static func make(runs: [CheckRun], now: Date) -> LineDetail {
        guard !runs.isEmpty else {
            return LineDetail(headline: "Nenhum check neste commit.", steps: [])
        }
        let completed = runs.filter { $0.status == .completed }.count
        let stillRunning = completed < runs.count
        let since = runs.compactMap(\.startedAt).min()

        let timing: String?
        if stillRunning {
            timing = since.map { "rodando há \(DurationText.format(now.timeIntervalSince($0)))" }
        } else if let since, let end = runs.compactMap(\.completedAt).max() {
            timing = "concluído em \(DurationText.format(end.timeIntervalSince(since)))"
        } else {
            timing = nil
        }

        let parts = [combinedLabel(runs, stillRunning: stillRunning), "Checks: \(completed) de \(runs.count)", timing]
        return LineDetail(
            headline: parts.compactMap { $0 }.joined(separator: " · "),
            steps: runs.map { step(for: $0, now: now) }
        )
    }

    /// Texto curto do status combinado: falha ganha de execução, execução ganha de verde.
    static func combinedLabel(_ runs: [CheckRun], stillRunning: Bool) -> String {
        if runs.contains(where: \.isFailure) { return "CI falhou" }
        if stillRunning { return "CI rodando" }
        return "CI verde"
    }

    private static func step(for run: CheckRun, now: Date) -> StageStep {
        switch run.status {
        case .completed:
            let duration = run.startedAt.flatMap { begin in run.completedAt.map { $0.timeIntervalSince(begin) } }
            return StageStep(
                title: run.name,
                state: run.isFailure ? .failed : .done,
                durationText: duration.map(DurationText.format),
                duration: duration
            )
        case .inProgress:
            let duration = run.startedAt.map { now.timeIntervalSince($0) }
            return StageStep(
                title: run.name,
                state: .running,
                durationText: duration.map(DurationText.format),
                duration: duration
            )
        case .queued:
            return StageStep(title: run.name, state: .pending, durationText: "na fila", duration: nil)
        }
    }
}

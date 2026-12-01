@testable import DevDeck
import Foundation
import Testing

@Suite("Detalhe da linha expandida")
struct LineDetailTests {
    private static let now = Date(timeIntervalSince1970: 10_000)

    /// Deploy criado em 9.898 (102 s antes de `now`); `buildingAt` e `readyAt` são relativos à criação.
    private static func deployment(
        state: DeploymentState,
        buildingAfterCreated: TimeInterval? = 8,
        readyAfterCreated: TimeInterval? = nil
    ) throws -> Deployment {
        let created: TimeInterval = 9_898
        var deployment = try makeDeployment(id: "d1", state: state, createdAt: created)
        deployment.buildingAt = buildingAfterCreated.map { Date(timeIntervalSince1970: created + $0) }
        deployment.readyAt = readyAfterCreated.map { Date(timeIntervalSince1970: created + $0) }
        return deployment
    }

    @Test("Formata durações como no protótipo")
    func durationFormat() {
        #expect(DurationText.format(8) == "8 s")
        #expect(DurationText.format(102) == "1m 42s")
        #expect(DurationText.format(185) == "3m 05s")
        #expect(DurationText.format(3_720) == "1h 02m")
    }

    @Test("Média usa só deploys prontos com readyAt do mesmo projeto")
    func averageOnlyReadyFromSameProject() throws {
        var first = try makeDeployment(id: "a", state: .ready, createdAt: 0)
        first.readyAt = Date(timeIntervalSince1970: 120)
        var second = try makeDeployment(id: "b", state: .ready, createdAt: 0)
        second.readyAt = Date(timeIntervalSince1970: 240)
        var otherProject = try makeDeployment(id: "c", state: .ready, createdAt: 0, projectId: "prj_api")
        otherProject.readyAt = Date(timeIntervalSince1970: 9_999)
        var failed = try makeDeployment(id: "e", state: .error, createdAt: 0)
        failed.readyAt = Date(timeIntervalSince1970: 500)
        let withoutReadyAt = try makeDeployment(id: "f", state: .ready, createdAt: 0)

        let deployments = [first, second, otherProject, failed, withoutReadyAt]

        #expect(DeploymentTimeline.averageReadyDuration(projectId: "prj_site", in: deployments) == 180)
        #expect(DeploymentTimeline.averageReadyDuration(projectId: "prj_nenhum", in: deployments) == nil)
    }

    @Test("Na fila: Na fila em andamento e o resto pendente")
    func queued() throws {
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .queued, buildingAfterCreated: nil),
            fineStages: nil,
            averageDuration: nil,
            now: Self.now
        )

        #expect(detail.headline == "Na fila há 1m 42s")
        #expect(detail.steps.map(\.state) == [.running, .pending, .pending])
        #expect(detail.steps[0].durationText == "1m 42s")
    }

    @Test("Construindo com média: resumo, duração do build em curso e etapa base")
    func buildingWithAverage() throws {
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .building),
            fineStages: nil,
            averageDuration: 130,
            now: Self.now
        )

        #expect(detail.headline == "Construindo há 1m 42s · média 2m 10s")
        #expect(detail.steps.map(\.title) == ["Na fila", "Build", "Pronto"])
        #expect(detail.steps.map(\.state) == [.done, .running, .pending])
        #expect(detail.steps[0].durationText == "8 s")
        #expect(detail.steps[1].durationText == "1m 34s")
    }

    @Test("Pronto: build termina em readyAt e o resumo traz o total")
    func ready() throws {
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .ready, readyAfterCreated: 130),
            fineStages: nil,
            averageDuration: nil,
            now: Self.now
        )

        #expect(detail.headline == "Pronto em 2m 10s")
        #expect(detail.steps.map(\.state) == [.done, .done, .done])
        #expect(detail.steps[1].durationText == "2m 02s")
    }

    @Test("Falha sem log: Build falhou e o terminal diz Falhou")
    func failedWithoutLog() throws {
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .error, readyAfterCreated: 130),
            fineStages: nil,
            averageDuration: nil,
            now: Self.now
        )

        #expect(detail.headline == "Falhou após 2m 10s")
        #expect(detail.steps.map(\.state) == [.done, .failed, .failed])
    }

    @Test("Com log lido, etapas finas substituem o Build e a última iniciada é a atual")
    func fineStagesInProgress() throws {
        let stages = [
            BuildStage(kind: .clone, startedAt: Date(timeIntervalSince1970: 9_906)),
            BuildStage(kind: .build, startedAt: Date(timeIntervalSince1970: 9_927))
        ]
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .building),
            fineStages: stages,
            averageDuration: nil,
            now: Self.now
        )

        #expect(detail.steps.map(\.title) == [
            "Na fila", "Clonando e instalando", "Build", "Deploy", "Verificações", "Pronto"
        ])
        #expect(detail.steps.map(\.state) == [.done, .done, .running, .pending, .pending, .pending])
        #expect(detail.steps[1].durationText == "21 s")
        #expect(detail.steps[2].durationText == "1m 13s")
    }

    @Test("Falha com log: a última etapa iniciada aparece como falhou, com duração até readyAt")
    func failedWithFineStages() throws {
        let stages = [
            BuildStage(kind: .clone, startedAt: Date(timeIntervalSince1970: 9_906)),
            BuildStage(kind: .build, startedAt: Date(timeIntervalSince1970: 9_927))
        ]
        let detail = DeploymentTimeline.make(
            deployment: try Self.deployment(state: .error, readyAfterCreated: 130),
            fineStages: stages,
            averageDuration: nil,
            now: Self.now
        )

        #expect(detail.steps.map(\.state) == [.done, .done, .failed, .pending, .pending, .failed])
        #expect(detail.steps[2].durationText == "1m 41s")
    }

    @Test("Barra: etapa pendente ou sem duração recebe a média das conhecidas")
    func pendingWeightUsesAverage() {
        let steps = [
            StageStep(title: "a", state: .done, durationText: nil, duration: 10),
            StageStep(title: "b", state: .pending, durationText: nil, duration: nil),
            StageStep(title: "c", state: .done, durationText: nil, duration: 30)
        ]

        #expect(StageStep.weights(for: steps) == [10, 20, 30])
    }

    private static func run(
        _ id: Int,
        _ name: String,
        status: CheckStatus,
        conclusion: CheckConclusion? = nil,
        started: TimeInterval? = nil,
        completed: TimeInterval? = nil
    ) -> CheckRun {
        CheckRun(
            id: id,
            name: name,
            status: status,
            conclusion: conclusion,
            startedAt: started.map { Date(timeIntervalSince1970: $0) },
            completedAt: completed.map { Date(timeIntervalSince1970: $0) }
        )
    }

    @Test("Checks em execução: N de M e tempo desde o primeiro início, com estados e durações")
    func checksRunning() {
        let runs = [
            Self.run(101, "conventions", status: .completed, conclusion: .success, started: 1_000, completed: 1_012),
            Self.run(102, "issue-link", status: .completed, conclusion: .success, started: 1_000, completed: 1_006),
            Self.run(103, "SwiftLint · Testes", status: .inProgress, started: 1_008),
            Self.run(104, "Vercel · Preview", status: .queued)
        ]

        let detail = ChecksSummary.make(runs: runs, now: Date(timeIntervalSince1970: 1_185))

        #expect(detail.headline == "CI rodando · Checks: 2 de 4 · rodando há 3m 05s")
        #expect(detail.steps.map(\.state) == [.done, .done, .running, .pending])
        #expect(detail.steps.map(\.durationText) == ["12 s", "6 s", "2m 57s", "na fila"])
    }

    @Test("Checks concluídos: CI verde e tempo total")
    func checksGreen() {
        let runs = [
            Self.run(101, "conventions", status: .completed, conclusion: .success, started: 1_000, completed: 1_012),
            Self.run(
                103,
                "SwiftLint · Testes",
                status: .completed,
                conclusion: .success,
                started: 1_008,
                completed: 1_055
            )
        ]

        let detail = ChecksSummary.make(runs: runs, now: Date(timeIntervalSince1970: 2_000))

        #expect(detail.headline == "CI verde · Checks: 2 de 2 · concluído em 55 s")
    }

    @Test("Check que falhou: CI falhou ganha de CI rodando")
    func checksFailedWhileRunning() {
        let runs = [
            Self.run(101, "conventions", status: .completed, conclusion: .failure, started: 1_000, completed: 1_012),
            Self.run(103, "SwiftLint · Testes", status: .inProgress, started: 1_008)
        ]

        let detail = ChecksSummary.make(runs: runs, now: Date(timeIntervalSince1970: 1_100))

        #expect(detail.headline.hasPrefix("CI falhou · Checks: 1 de 2"))
        #expect(detail.steps[0].state == .failed)
    }

    @Test("Sem check runs: texto de vazio, sem etapas")
    func checksEmpty() {
        let detail = ChecksSummary.make(runs: [], now: Self.now)

        #expect(detail.headline == "Nenhum check neste commit.")
        #expect(detail.steps.isEmpty)
    }
}

@testable import DevDeck
import Foundation
import Testing

@MainActor
private func makeExpansionStore(
    deployments: [Deployment] = [],
    pullRequests: [PullRequest] = [],
    vercel: FakeVercelClient? = nil,
    github: FakeGitHubClient? = nil
) async throws -> StatusStore {
    let vercelClient = vercel ?? FakeVercelClient(
        projects: [project],
        deploymentsByProject: [project.id: deployments]
    )
    let githubClient = github ?? FakeGitHubClient(pullRequests: pullRequests)
    let store = StatusStore(
        keychain: FakeKeychainStore([.vercel: "t-vercel", .github: "t-github"]),
        vercel: vercelClient,
        github: githubClient,
        settings: makeSettings(monitored: [project.id], repositories: ["acme/devdeck"])
    )
    await store.refresh()
    return store
}

@MainActor
@Suite("ExpandedLineStore")
struct ExpandedLineStoreTests {
    private static func buildingDeployment() throws -> Deployment {
        try makeDeployment(id: "d1", state: .building, createdAt: 100)
    }

    private static func pullRequest() throws -> PullRequest {
        try makePullRequest(id: 1, number: 21, repository: "acme/devdeck", role: .authored)
    }

    private static func event(_ text: String, at seconds: TimeInterval) -> BuildLogEvent {
        BuildLogEvent(createdAt: Date(timeIntervalSince1970: seconds), text: text)
    }

    @Test("Tocar expande a linha e tocar de novo recolhe")
    func togglesExpansion() async throws {
        let store = try await makeExpansionStore(deployments: [Self.buildingDeployment()])

        await store.toggleExpanded(.deployment(id: "d1"))
        #expect(store.expansion.expanded == .deployment(id: "d1"))

        await store.toggleExpanded(.deployment(id: "d1"))
        #expect(store.expansion.expanded == nil)
    }

    @Test("Só uma linha expandida: abrir outra recolhe a atual, mesmo entre abas")
    func oneExpandedAtATime() async throws {
        let store = try await makeExpansionStore(
            deployments: [Self.buildingDeployment()],
            pullRequests: [Self.pullRequest()]
        )

        await store.toggleExpanded(.deployment(id: "d1"))
        await store.toggleExpanded(.pullRequest(id: 1))

        #expect(store.expansion.expanded == .pullRequest(id: 1))
    }

    @Test("Linha que sai do snapshot é recolhida")
    func vanishedLineCollapses() async throws {
        let store = try await makeExpansionStore(
            deployments: [Self.buildingDeployment()],
            pullRequests: [Self.pullRequest()]
        )

        for key in [LineKey.deployment(id: "d1"), .pullRequest(id: 1)] {
            await store.toggleExpanded(key)
            await store.expansion.refresh(deployments: [], pullRequests: [])
            #expect(store.expansion.expanded == nil)
        }
    }

    @Test("Linha recolhida não gera chamada extra, mesmo com refresh")
    func collapsedLinesCostNothing() async throws {
        let deployments = [try Self.buildingDeployment()]
        let vercel = FakeVercelClient(projects: [project], deploymentsByProject: [project.id: deployments])
        let github = FakeGitHubClient(pullRequests: [try Self.pullRequest()])
        let store = try await makeExpansionStore(vercel: vercel, github: github)

        await store.refresh()

        #expect(vercel.buildEventCalls.isEmpty)
        #expect(github.headShaCalls.isEmpty)
        #expect(github.checkRunCalls.isEmpty)
    }

    @Test("Deploy em andamento relê o log a cada refresh do StatusStore")
    func inProgressRereadsLog() async throws {
        let vercel = FakeVercelClient(
            projects: [project],
            deploymentsByProject: [project.id: [try Self.buildingDeployment()]],
            buildEvents: ["d1": [Self.event("Cloning github.com/acme/web", at: 100)]]
        )
        let store = try await makeExpansionStore(vercel: vercel)

        await store.toggleExpanded(.deployment(id: "d1"))
        #expect(vercel.buildEventCalls.count == 1)

        await store.refresh()
        #expect(vercel.buildEventCalls.count == 2)
        #expect(store.expansion.buildStages?.map(\.kind) == [.clone])
    }

    @Test("Deploy pronto não lê log")
    func readyDoesNotReadLog() async throws {
        let ready = try makeDeployment(id: "d1", state: .ready, createdAt: 100)
        let vercel = FakeVercelClient(projects: [project], deploymentsByProject: [project.id: [ready]])
        let store = try await makeExpansionStore(vercel: vercel)

        await store.toggleExpanded(.deployment(id: "d1"))
        await store.refresh()

        #expect(vercel.buildEventCalls.isEmpty)
        #expect(store.expansion.buildStages == nil)
    }

    @Test("Deploy com erro lê o log uma vez, não a cada refresh")
    func failedReadsLogOnce() async throws {
        let failed = try makeDeployment(id: "d1", state: .error, createdAt: 100)
        let vercel = FakeVercelClient(projects: [project], deploymentsByProject: [project.id: [failed]])
        let store = try await makeExpansionStore(vercel: vercel)

        await store.toggleExpanded(.deployment(id: "d1"))
        await store.refresh()

        #expect(vercel.buildEventCalls.count == 1)
    }

    @Test("Falha ao ler o log cai nas etapas base, sem erro na linha")
    func logFailureFallsBackSilently() async throws {
        let vercel = FakeVercelClient(
            projects: [project],
            deploymentsByProject: [project.id: [try Self.buildingDeployment()]],
            buildEventsError: FakeFailure()
        )
        let store = try await makeExpansionStore(vercel: vercel)

        await store.toggleExpanded(.deployment(id: "d1"))

        #expect(store.expansion.expanded == .deployment(id: "d1"))
        #expect(store.expansion.buildStages == nil)
    }

    @Test("Log sem marcador conhecido cai nas etapas base")
    func unknownLogFallsBack() async throws {
        let vercel = FakeVercelClient(
            projects: [project],
            deploymentsByProject: [project.id: [try Self.buildingDeployment()]],
            buildEvents: ["d1": [Self.event("Something new", at: 100)]]
        )
        let store = try await makeExpansionStore(vercel: vercel)

        await store.toggleExpanded(.deployment(id: "d1"))

        #expect(store.expansion.buildStages == nil)
    }

    @Test("PR: busca o head sha uma vez e recarrega só os check runs no refresh")
    func pullRequestChecks() async throws {
        let run = CheckRun(
            id: 1,
            name: "conventions",
            status: .completed,
            conclusion: .success,
            startedAt: nil,
            completedAt: nil
        )
        let github = FakeGitHubClient(
            pullRequests: [try Self.pullRequest()],
            checkRuns: ["9f2c1ab3e4d5f60718293a4b5c6d7e8f90a1b2c3": [run]]
        )
        let store = try await makeExpansionStore(github: github)

        await store.toggleExpanded(.pullRequest(id: 1))
        #expect(store.expansion.checks?.value == [run])
        #expect(github.headShaCalls.count == 1)
        #expect(github.checkRunCalls.count == 1)

        await store.refresh()
        #expect(github.headShaCalls.count == 1)
        #expect(github.checkRunCalls.count == 2)
    }

    @Test("Falha dos check runs fica na linha expandida, sem derrubar a lista")
    func checksFailureStaysLocal() async throws {
        let github = FakeGitHubClient(pullRequests: [try Self.pullRequest()], checkRunsError: FakeFailure())
        let store = try await makeExpansionStore(github: github)

        await store.toggleExpanded(.pullRequest(id: 1))

        #expect(store.expansion.checks?.isFailed == true)
        #expect(store.pullRequests.count == 1)
    }
}

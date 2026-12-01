@testable import DevDeck
import Foundation

/// Registra chamadas de um fake. Classe para contar mesmo com o fake copiado por valor.
final class CallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return entries.isEmpty
    }

    func record(_ entry: String) {
        lock.lock()
        entries.append(entry)
        lock.unlock()
    }
}

struct FakeVercelClient: VercelClientProtocol {
    var teams: [VercelTeam] = []
    var projects: [VercelProject] = []
    var deploymentsByProject: [String: [Deployment]] = [:]
    var error: (any Error)?
    /// Log de build por deployment id.
    var buildEvents: [String: [BuildLogEvent]] = [:]
    var buildEventsError: (any Error)?
    let buildEventCalls = CallLog()

    func fetchTeams(token: String) async throws -> [VercelTeam] {
        if let error { throw error }
        return teams
    }

    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject] {
        if let error { throw error }
        return projects
    }

    func fetchDeployments(projectId: String, token: String, teamId: String?, limit: Int) async throws -> [Deployment] {
        if let error { throw error }
        return deploymentsByProject[projectId] ?? []
    }

    func fetchBuildEvents(deploymentId: String, token: String, teamId: String?) async throws -> [BuildLogEvent] {
        buildEventCalls.record(deploymentId)
        if let buildEventsError { throw buildEventsError }
        return buildEvents[deploymentId] ?? []
    }
}

struct FakeGitHubClient: GitHubClientProtocol {
    var pullRequests: [PullRequest] = []
    var repositories: [GitHubRepository] = []
    var organizations: [GitHubOrganization] = []
    /// PRs abertos por login de organização.
    var organizationPullRequests: [String: [PullRequest]] = [:]
    var error: (any Error)?
    var organizationsError: (any Error)?
    /// Head sha de qualquer PR (fake simples).
    var headSha = "9f2c1ab3e4d5f60718293a4b5c6d7e8f90a1b2c3"
    /// Check runs por sha.
    var checkRuns: [String: [CheckRun]] = [:]
    var checkRunsError: (any Error)?
    let headShaCalls = CallLog()
    let checkRunCalls = CallLog()

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if let error { throw error }
        return pullRequests
    }

    func fetchRepositories(token: String) async throws -> [GitHubRepository] {
        if let error { throw error }
        return repositories
    }

    func fetchOrganizations(token: String) async throws -> [GitHubOrganization] {
        if let organizationsError { throw organizationsError }
        if let error { throw error }
        return organizations
    }

    func fetchOrganizationPullRequests(login: String, token: String) async throws -> [PullRequest] {
        if let error { throw error }
        return organizationPullRequests[login] ?? []
    }

    func fetchHeadSha(repository: String, number: Int, token: String) async throws -> String {
        headShaCalls.record("\(repository)#\(number)")
        if let error { throw error }
        return headSha
    }

    func fetchCheckRuns(repository: String, sha: String, token: String) async throws -> [CheckRun] {
        checkRunCalls.record(sha)
        if let checkRunsError { throw checkRunsError }
        return checkRuns[sha] ?? []
    }
}

struct FakeFailure: Error {}

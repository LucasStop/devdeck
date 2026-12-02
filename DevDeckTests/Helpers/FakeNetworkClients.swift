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
    /// Projetos por token; sem entrada, vale `projects`.
    var projectsByToken: [String: [VercelProject]] = [:]
    /// Tokens cujas chamadas falham (erro de uma conta só).
    var failingTokens: Set<String> = []
    /// Login por token. Sem entrada, `fetchLogin` falha como token inválido.
    var logins: [String: String] = [:]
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

    func fetchLogin(token: String) async throws -> String {
        guard let login = logins[token], !failingTokens.contains(token) else { throw FakeFailure() }
        return login
    }

    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject] {
        if failingTokens.contains(token) { throw FakeFailure() }
        if let error { throw error }
        return projectsByToken[token] ?? projects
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
    /// PRs, repositórios e organizações por token; sem entrada, valem os globais acima.
    var pullRequestsByToken: [String: [PullRequest]] = [:]
    var repositoriesByToken: [String: [GitHubRepository]] = [:]
    var organizationsByToken: [String: [GitHubOrganization]] = [:]
    /// Tokens cujas chamadas falham (erro de uma conta só).
    var failingTokens: Set<String> = []
    /// Login por token. Sem entrada, `fetchLogin` falha como token inválido.
    var logins: [String: String] = [:]
    /// PRs abertos por login de organização.
    var organizationPullRequests: [String: [PullRequest]] = [:]
    /// Organizações cuja busca falha (as outras seguem carregando).
    var organizationErrors: [String: any Error] = [:]
    var error: (any Error)?
    var organizationsError: (any Error)?
    /// Head sha de qualquer PR (fake simples).
    var headSha = "9f2c1ab3e4d5f60718293a4b5c6d7e8f90a1b2c3"
    /// Check runs por sha.
    var checkRuns: [String: [CheckRun]] = [:]
    var checkRunsError: (any Error)?
    /// Registra cada `fetchPullRequests` (busca de PRs dos repositórios).
    var searchCalls = CallLog()
    let headShaCalls = CallLog()
    let checkRunCalls = CallLog()

    func fetchLogin(token: String) async throws -> String {
        guard let login = logins[token], !failingTokens.contains(token) else { throw FakeFailure() }
        return login
    }

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if failingTokens.contains(token) { throw FakeFailure() }
        searchCalls.record(token)
        if let error { throw error }
        return pullRequestsByToken[token] ?? pullRequests
    }

    func fetchRepositories(token: String) async throws -> [GitHubRepository] {
        if failingTokens.contains(token) { throw FakeFailure() }
        if let error { throw error }
        return repositoriesByToken[token] ?? repositories
    }

    func fetchOrganizations(token: String) async throws -> [GitHubOrganization] {
        if failingTokens.contains(token) { throw FakeFailure() }
        if let organizationsError { throw organizationsError }
        if let error { throw error }
        return organizationsByToken[token] ?? organizations
    }

    func fetchOrganizationPullRequests(login: String, token: String) async throws -> [PullRequest] {
        if failingTokens.contains(token) { throw FakeFailure() }
        if let error { throw error }
        if let organizationError = organizationErrors[login] { throw organizationError }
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

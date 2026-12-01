@testable import DevDeck
import Foundation

struct FakeVercelClient: VercelClientProtocol {
    var teams: [VercelTeam] = []
    var projects: [VercelProject] = []
    var deploymentsByProject: [String: [Deployment]] = [:]
    var error: (any Error)?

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
}

struct FakeGitHubClient: GitHubClientProtocol {
    var pullRequests: [PullRequest] = []
    var repositories: [GitHubRepository] = []
    var error: (any Error)?

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if let error { throw error }
        return pullRequests
    }

    func fetchRepositories(token: String) async throws -> [GitHubRepository] {
        if let error { throw error }
        return repositories
    }
}

struct FakeFailure: Error {}

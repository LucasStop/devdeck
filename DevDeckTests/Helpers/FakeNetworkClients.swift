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
    var organizations: [GitHubOrganization] = []
    /// PRs abertos por login de organização.
    var organizationPullRequests: [String: [PullRequest]] = [:]
    var error: (any Error)?
    var organizationsError: (any Error)?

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
}

struct FakeFailure: Error {}

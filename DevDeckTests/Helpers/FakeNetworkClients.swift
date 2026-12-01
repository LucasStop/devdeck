@testable import DevDeck
import Foundation

struct FakeVercelClient: VercelClientProtocol {
    var projects: [VercelProject] = []
    var deploymentsByProject: [String: [Deployment]] = [:]
    var error: (any Error)?

    func fetchProjects(token: String) async throws -> [VercelProject] {
        if let error { throw error }
        return projects
    }

    func fetchDeployments(projectId: String, token: String, limit: Int) async throws -> [Deployment] {
        if let error { throw error }
        return deploymentsByProject[projectId] ?? []
    }
}

struct FakeGitHubClient: GitHubClientProtocol {
    var pullRequests: [PullRequest] = []
    var error: (any Error)?

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        if let error { throw error }
        return pullRequests
    }
}

struct FakeFailure: Error {}

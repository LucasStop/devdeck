@testable import DevDeck
import Foundation

struct FakeEASClient: EASClientProtocol {
    var projects: [EASProject] = []
    var buildsByProject: [String: [EASBuild]] = [:]
    var failingTokens: Set<String> = []
    var photo: String?

    func fetchLogin(token: String) async throws -> String { "acme" }

    func fetchPhotoURL(token: String) async -> String? { photo }

    func fetchProjects(token: String) async throws -> [EASProject] {
        if failingTokens.contains(token) { throw FakeFailure() }
        return projects
    }

    func fetchBuilds(project: EASProject, token: String, limit: Int) async throws -> [EASBuild] {
        buildsByProject[project.id] ?? []
    }
}

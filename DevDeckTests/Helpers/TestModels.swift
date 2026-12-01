@testable import DevDeck
import Foundation
import Testing

let project = VercelProject(id: "prj_site", name: "site-pucpr")

func makeDeployment(
    id: String,
    state: DeploymentState,
    createdAt: TimeInterval,
    projectId: String = project.id,
    projectName: String = project.name,
    branch: String = "main"
) throws -> Deployment {
    Deployment(
        id: id,
        projectId: projectId,
        projectName: projectName,
        state: state,
        branch: branch,
        createdAt: Date(timeIntervalSince1970: createdAt),
        url: try #require(URL(string: "https://example.test/\(id)"))
    )
}

func makePullRequest(
    id: Int,
    number: Int,
    repository: String,
    role: PullRequestRole,
    updatedAt: TimeInterval = 100
) throws -> PullRequest {
    PullRequest(
        id: id,
        number: number,
        title: "feat: exemplo \(number)",
        repository: repository,
        author: "octocat",
        role: role,
        updatedAt: Date(timeIntervalSince1970: updatedAt),
        url: try #require(URL(string: "https://github.com/\(repository)/pull/\(number)"))
    )
}

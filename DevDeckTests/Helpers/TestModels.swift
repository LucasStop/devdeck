@testable import DevDeck
import Foundation
import Testing

let project = VercelProject(id: "prj_site", name: "site-pucpr")

/// Contas de teste com id fixo. Os ids são de teste; o token de cada uma segue a chave de produção.
enum TestAccounts {
    static let github = Account(
        id: UUID(uuidString: "11111111-1111-4111-8111-111111111111") ?? UUID(),
        service: .github, label: "Pessoal", login: "lucas"
    )
    static let vercel = Account(
        id: UUID(uuidString: "22222222-2222-4222-8222-222222222222") ?? UUID(),
        service: .vercel, label: "Pessoal", login: "lucas"
    )
    static let workGitHub = Account(
        id: UUID(uuidString: "33333333-3333-4333-8333-333333333333") ?? UUID(),
        service: .github, label: "Trabalho", login: "empresa-x"
    )
    static let workVercel = Account(
        id: UUID(uuidString: "44444444-4444-4444-8444-444444444444") ?? UUID(),
        service: .vercel, label: "Trabalho", login: "time-x"
    )
}

extension KeychainAccount {
    /// Chaves dos testes: mesma regra de produção ("<serviço>.<uuid>") para as contas de `TestAccounts`.
    static let github = KeychainAccount.token(for: TestAccounts.github)
    static let vercel = KeychainAccount.token(for: TestAccounts.vercel)
}

func makeDeployment(
    id: String,
    state: DeploymentState,
    createdAt: TimeInterval,
    projectId: String = project.id,
    projectName: String = project.name,
    branch: String = "main",
    accountId: UUID? = nil
) throws -> Deployment {
    var deployment = Deployment(
        id: id,
        projectId: projectId,
        projectName: projectName,
        state: state,
        branch: branch,
        createdAt: Date(timeIntervalSince1970: createdAt),
        url: try #require(URL(string: "https://example.test/\(id)"))
    )
    deployment.accountId = accountId
    return deployment
}

func makePullRequest(
    id: Int,
    number: Int,
    repository: String,
    role: PullRequestRole,
    updatedAt: TimeInterval = 100,
    accountId: UUID? = nil
) throws -> PullRequest {
    var pullRequest = PullRequest(
        id: id,
        number: number,
        title: "feat: exemplo \(number)",
        repository: repository,
        author: "octocat",
        role: role,
        updatedAt: Date(timeIntervalSince1970: updatedAt),
        url: try #require(URL(string: "https://github.com/\(repository)/pull/\(number)"))
    )
    pullRequest.accountId = accountId
    return pullRequest
}

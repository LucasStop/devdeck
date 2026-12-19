import Foundation

protocol GitHubClientProtocol: Sendable {
    func fetchPullRequests(token: String) async throws -> [PullRequest]
    func fetchRepositories(token: String) async throws -> [GitHubRepository]
    func fetchOrganizations(token: String) async throws -> [GitHubOrganization]
    func fetchOrganizationPullRequests(login: String, token: String) async throws -> [PullRequest]
    /// `repository` é `owner/repo`. Só para a linha expandida.
    func fetchHeadSha(repository: String, number: Int, token: String) async throws -> String
    func fetchCheckRuns(repository: String, sha: String, token: String) async throws -> [CheckRun]
    /// Login da conta do token (`GET /user`). Usado para validar o token e mostrar o nome da conta.
    func fetchLogin(token: String) async throws -> String
    /// Execuções de workflow em andamento de `owner/repo`. `etag` da resposta anterior: 304 vira `.notModified`.
    func fetchWorkflowRuns(repository: String, token: String, etag: String?) async throws -> WorkflowRunsResult
    /// Estado do CI do último commit de cada PR, por `nodeId`. PR sem checks fica de fora.
    func fetchCIStates(nodeIds: [String], token: String) async throws -> [String: CIStatus]
}

extension GitHubClientProtocol {
    func fetchCIStates(nodeIds: [String], token: String) async throws -> [String: CIStatus] { [:] }
}

struct GitHubClient: GitHubClientProtocol, Sendable {
    /// Até 500 repositórios (5 páginas de 100). Acima disso a lista de Ajustes fica incompleta, aceito no MVP.
    static let repositoryPageSize = 100
    static let maxRepositoryPages = 5

    let apiClient: APIClient
    let baseURLString: String

    init(
        apiClient: APIClient = APIClient(),
        baseURLString: String = "https://api.github.com"
    ) {
        self.apiClient = apiClient
        self.baseURLString = baseURLString
    }

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        // Em sequência: buscas concorrentes ajudam a disparar o limite secundário do GitHub.
        let authored = try await searchPullRequests(
            query: "is:pr is:open author:@me",
            role: .authored,
            token: token
        )
        let reviewRequested = try await searchPullRequests(
            query: "is:pr is:open review-requested:@me",
            role: .reviewRequested,
            token: token
        )

        let combined = authored + reviewRequested
        var seen = Set<Int>()
        return combined
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func fetchRepositories(token: String) async throws -> [GitHubRepository] {
        var repositories: [GitHubRepository] = []
        for page in 1...Self.maxRepositoryPages {
            let request = try makeRequest(
                path: "/user/repos",
                queryItems: [
                    URLQueryItem(name: "per_page", value: String(Self.repositoryPageSize)),
                    URLQueryItem(name: "page", value: String(page))
                ],
                token: token
            )
            let items: [RepositoryDTO] = try await apiClient.send(request)
            repositories += items.map { GitHubRepository(id: $0.id, fullName: $0.fullName) }
            if items.count < Self.repositoryPageSize { break }
        }
        return repositories
    }

    /// Uma query por organização marcada: `org:` com vários valores não é garantido como OR na busca.
    func fetchOrganizationPullRequests(login: String, token: String) async throws -> [PullRequest] {
        try await searchPullRequests(
            query: "is:pr is:open org:\(login)",
            role: .organization,
            token: token
        )
    }

    func fetchHeadSha(repository: String, number: Int, token: String) async throws -> String {
        let request = try makeRequest(path: "/repos/\(repository)/pulls/\(number)", queryItems: [], token: token)
        let item: PullRequestDetailDTO = try await apiClient.send(request)
        guard !item.head.sha.isEmpty else {
            throw APIError.decodingFailed("GitHub pull request missing head sha")
        }
        return item.head.sha
    }

    func fetchCheckRuns(repository: String, sha: String, token: String) async throws -> [CheckRun] {
        let request = try makeRequest(
            path: "/repos/\(repository)/commits/\(sha)/check-runs",
            queryItems: [URLQueryItem(name: "per_page", value: "100")],
            token: token
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response: CheckRunsResponse = try await apiClient.send(request, decoder: decoder)
        return response.checkRuns.map { item in
            CheckRun(
                id: item.id,
                name: item.name,
                status: CheckStatus(rawValue: item.status) ?? .queued,
                conclusion: item.conclusion.map(Self.conclusion(from:)),
                startedAt: item.startedAt,
                completedAt: item.completedAt
            )
        }
    }

    func fetchLogin(token: String) async throws -> String {
        let request = try makeRequest(path: "/user", queryItems: [], token: token)
        let user: GitHubUserDTO = try await apiClient.send(request)
        guard !user.login.isEmpty else {
            throw APIError.decodingFailed("GitHub user missing login")
        }
        return user.login
    }

    /// Sem filtro de status na chamada (o GitHub aceita um por vez): pega as 20 mais recentes e mantém
    /// só as em andamento. Com `If-None-Match`, 304 não gasta a cota primária.
    func fetchWorkflowRuns(repository: String, token: String, etag: String?) async throws -> WorkflowRunsResult {
        var request = try makeRequest(
            path: "/repos/\(repository)/actions/runs",
            queryItems: [URLQueryItem(name: "per_page", value: "20")],
            token: token
        )
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response: ConditionalResponse<WorkflowRunsResponse> = try await apiClient.sendConditional(
            request,
            decoder: decoder
        )
        switch response {
        case .notModified:
            return .notModified
        case let .modified(body, etag):
            let runs = try body.workflowRuns.compactMap { try Self.mapWorkflowRun($0, repository: repository) }
            return .runs(runs, etag: etag)
        }
    }

    private static func mapWorkflowRun(_ item: WorkflowRunDTO, repository: String) throws -> WorkflowRun? {
        guard let status = WorkflowRunStatus(rawValue: item.status) else { return nil }
        guard let url = URL(string: item.htmlUrl),
              url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false else {
            throw APIError.decodingFailed("GitHub workflow run missing valid https html_url")
        }
        return WorkflowRun(
            id: item.id,
            workflow: item.name ?? "Workflow",
            repository: repository,
            branch: item.headBranch ?? "-",
            event: item.event,
            status: status,
            startedAt: item.runStartedAt ?? item.createdAt,
            url: url
        )
    }

    /// Conclusões que não passam viram `.failed`; as que não contam como falha viram `.neutral`/`.skipped`.
    private static func conclusion(from raw: String) -> CheckConclusion {
        switch raw {
        case "success": .success
        case "failure": .failure
        case "neutral", "stale": .neutral
        case "skipped": .skipped
        default: .failed
        }
    }

    // ponytail: uma página de 100 orgs, paginar como repos se alguém passar desse limite
    /// Organizações do token. Uma página de 100: conta pessoal raramente passa disso.
    func fetchOrganizations(token: String) async throws -> [GitHubOrganization] {
        let request = try makeRequest(
            path: "/user/orgs",
            queryItems: [URLQueryItem(name: "per_page", value: "100")],
            token: token
        )
        let items: [OrganizationDTO] = try await apiClient.send(request)
        return try items.map { item in
            guard !item.login.isEmpty else {
                throw APIError.decodingFailed("GitHub organization missing login")
            }
            return GitHubOrganization(id: item.id, login: item.login)
        }
    }

    private func searchPullRequests(
        query: String,
        role: PullRequestRole,
        token: String
    ) async throws -> [PullRequest] {
        let request = try makeRequest(
            path: "/search/issues",
            queryItems: [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "sort", value: "updated"),
                URLQueryItem(name: "order", value: "desc"),
                URLQueryItem(name: "per_page", value: "100")
            ],
            token: token
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let response: SearchIssuesResponse = try await apiClient.send(request, decoder: decoder)
        return try response.items.map { item in
            try mapPullRequest(item, role: role)
        }
    }

    func makeRequest(path: String, queryItems: [URLQueryItem], token: String) throws -> URLRequest {
        guard var components = URLComponents(string: baseURLString) else {
            throw APIError.invalidURL
        }
        components.path = path
        components.queryItems = queryItems
        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        return request
    }

    private func mapPullRequest(_ item: SearchIssueItemDTO, role: PullRequestRole) throws -> PullRequest {
        guard !item.title.isEmpty,
              let htmlURL = URL(string: item.htmlUrl),
              htmlURL.scheme?.lowercased() == "https",
              let host = htmlURL.host,
              !host.isEmpty else {
            throw APIError.decodingFailed("GitHub pull request missing title or valid https html_url")
        }

        let repository = try parseRepository(from: item.repositoryUrl)
        return PullRequest(
            id: item.id,
            number: item.number,
            title: item.title,
            repository: repository,
            author: item.user.login,
            role: role,
            updatedAt: item.updatedAt,
            url: htmlURL,
            nodeId: item.nodeId
        )
    }

    private func parseRepository(from repositoryURLString: String) throws -> String {
        guard let url = URL(string: repositoryURLString) else {
            throw APIError.decodingFailed("Invalid GitHub repository_url")
        }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count >= 2 else {
            throw APIError.decodingFailed("GitHub repository_url missing owner/repo")
        }
        let owner = components[components.count - 2]
        let repo = components[components.count - 1]
        return "\(owner)/\(repo)"
    }
}

private struct SearchIssuesResponse: Decodable, Sendable {
    let items: [SearchIssueItemDTO]
}

private struct SearchIssueItemDTO: Decodable, Sendable {
    let id: Int
    let nodeId: String?
    let number: Int
    let title: String
    let htmlUrl: String
    let repositoryUrl: String
    let updatedAt: Date
    let user: GitHubUserDTO

    enum CodingKeys: String, CodingKey {
        case id
        case nodeId = "node_id"
        case number
        case title
        case htmlUrl = "html_url"
        case repositoryUrl = "repository_url"
        case updatedAt = "updated_at"
        case user
    }
}

private struct GitHubUserDTO: Decodable, Sendable {
    let login: String
}

private struct RepositoryDTO: Decodable, Sendable {
    let id: Int
    let fullName: String

    enum CodingKeys: String, CodingKey {
        case id
        case fullName = "full_name"
    }
}

private struct OrganizationDTO: Decodable, Sendable {
    let id: Int
    let login: String
}

private struct PullRequestDetailDTO: Decodable, Sendable {
    let head: HeadDTO

    struct HeadDTO: Decodable, Sendable {
        let sha: String
    }
}

private struct CheckRunsResponse: Decodable, Sendable {
    let checkRuns: [CheckRunDTO]

    enum CodingKeys: String, CodingKey {
        case checkRuns = "check_runs"
    }
}

private struct CheckRunDTO: Decodable, Sendable {
    let id: Int
    let name: String
    let status: String
    let conclusion: String?
    let startedAt: Date?
    let completedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case status
        case conclusion
        case startedAt = "started_at"
        case completedAt = "completed_at"
    }
}

private struct WorkflowRunsResponse: Decodable, Sendable {
    let workflowRuns: [WorkflowRunDTO]

    enum CodingKeys: String, CodingKey {
        case workflowRuns = "workflow_runs"
    }
}

private struct WorkflowRunDTO: Decodable, Sendable {
    let id: Int
    let name: String?
    let headBranch: String?
    let event: String
    let status: String
    let htmlUrl: String
    let createdAt: Date
    let runStartedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case headBranch = "head_branch"
        case event
        case status
        case htmlUrl = "html_url"
        case createdAt = "created_at"
        case runStartedAt = "run_started_at"
    }
}

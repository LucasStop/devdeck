import Foundation

protocol GitHubClientProtocol: Sendable {
    func fetchPullRequests(token: String) async throws -> [PullRequest]
    func fetchRepositories(token: String) async throws -> [GitHubRepository]
}

struct GitHubClient: GitHubClientProtocol, Sendable {
    /// Até 500 repositórios (5 páginas de 100). Acima disso a lista de Ajustes fica incompleta, aceito no MVP.
    static let repositoryPageSize = 100
    static let maxRepositoryPages = 5

    private let apiClient: APIClient
    private let baseURLString: String

    init(
        apiClient: APIClient = APIClient(),
        baseURLString: String = "https://api.github.com"
    ) {
        self.apiClient = apiClient
        self.baseURLString = baseURLString
    }

    func fetchPullRequests(token: String) async throws -> [PullRequest] {
        async let authored = searchPullRequests(
            query: "is:pr is:open author:@me",
            role: .authored,
            token: token
        )
        async let reviewRequested = searchPullRequests(
            query: "is:pr is:open review-requested:@me",
            role: .reviewRequested,
            token: token
        )

        let combined = try await authored + reviewRequested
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

    private func makeRequest(path: String, queryItems: [URLQueryItem], token: String) throws -> URLRequest {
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
            url: htmlURL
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
    let number: Int
    let title: String
    let htmlUrl: String
    let repositoryUrl: String
    let updatedAt: Date
    let user: GitHubUserDTO

    enum CodingKeys: String, CodingKey {
        case id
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

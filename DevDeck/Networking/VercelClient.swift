import Foundation

protocol VercelClientProtocol: Sendable {
    func fetchTeams(token: String) async throws -> [VercelTeam]
    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject]
    func fetchDeployments(projectId: String, token: String, teamId: String?, limit: Int) async throws -> [Deployment]
    func fetchBuildEvents(deploymentId: String, token: String, teamId: String?) async throws -> [BuildLogEvent]
    /// Username da conta do token (`GET /v2/user`). Usado para validar o token e mostrar o nome da conta.
    func fetchLogin(token: String) async throws -> String
}

struct VercelClient: VercelClientProtocol, Sendable {
    private let apiClient: APIClient
    private let baseURLString: String

    init(
        apiClient: APIClient = APIClient(),
        baseURLString: String = "https://api.vercel.com"
    ) {
        self.apiClient = apiClient
        self.baseURLString = baseURLString
    }

    func fetchTeams(token: String) async throws -> [VercelTeam] {
        let request = try makeRequest(
            path: "/v2/teams",
            queryItems: [URLQueryItem(name: "limit", value: "100")],
            token: token
        )
        let response: TeamsResponse = try await apiClient.send(request)

        return try response.teams.map { item in
            guard !item.id.isEmpty, !item.name.isEmpty else {
                throw APIError.decodingFailed("Vercel team missing id or name")
            }
            return VercelTeam(id: item.id, name: item.name)
        }
    }

    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject] {
        let queryItems = [URLQueryItem(name: "limit", value: "100")] + teamQueryItems(teamId)
        let request = try makeRequest(path: "/v9/projects", queryItems: queryItems, token: token)
        let response: ProjectsResponse = try await apiClient.send(request)

        return try response.projects.map { item in
            guard !item.id.isEmpty, !item.name.isEmpty else {
                throw APIError.decodingFailed("Vercel project missing id or name")
            }
            return VercelProject(id: item.id, name: item.name)
        }
    }

    func fetchDeployments(
        projectId: String,
        token: String,
        teamId: String?,
        limit: Int
    ) async throws -> [Deployment] {
        let queryItems = [
            URLQueryItem(name: "projectId", value: projectId),
            URLQueryItem(name: "limit", value: String(limit))
        ] + teamQueryItems(teamId)
        let request = try makeRequest(path: "/v6/deployments", queryItems: queryItems, token: token)
        let response: DeploymentsResponse = try await apiClient.send(request)

        return try response.deployments.map { item in
            try mapDeployment(item, projectId: projectId)
        }
    }

    /// Log de build do deployment. Limite fixo: as etapas finas só precisam dos marcadores, não do log inteiro.
    func fetchBuildEvents(deploymentId: String, token: String, teamId: String?) async throws -> [BuildLogEvent] {
        let queryItems = [
            URLQueryItem(name: "builds", value: "1"),
            URLQueryItem(name: "limit", value: "200")
        ] + teamQueryItems(teamId)
        let request = try makeRequest(
            path: "/v3/deployments/\(deploymentId)/events",
            queryItems: queryItems,
            token: token
        )
        let response: [BuildEventDTO] = try await apiClient.send(request)
        return response.map { event in
            BuildLogEvent(createdAt: Date(timeIntervalSince1970: Double(event.created) / 1_000.0), text: event.text)
        }
    }

    func fetchLogin(token: String) async throws -> String {
        let request = try makeRequest(path: "/v2/user", queryItems: [], token: token)
        let response: UserResponse = try await apiClient.send(request)
        guard !response.user.username.isEmpty else {
            throw APIError.decodingFailed("Vercel user missing username")
        }
        return response.user.username
    }

    private func teamQueryItems(_ teamId: String?) -> [URLQueryItem] {
        guard let teamId, !teamId.isEmpty else { return [] }
        return [URLQueryItem(name: "teamId", value: teamId)]
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem],
        token: String
    ) throws -> URLRequest {
        guard var components = URLComponents(string: baseURLString) else {
            throw APIError.invalidURL
        }
        components.path = path
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func mapDeployment(_ item: DeploymentDTO, projectId: String) throws -> Deployment {
        guard !item.uid.isEmpty, !item.name.isEmpty else {
            throw APIError.decodingFailed("Vercel deployment missing uid or name")
        }

        let state = item.readyState ?? item.state ?? .unknown
        let branch = item.meta?.branch ?? "—"
        let createdAt = Date(timeIntervalSince1970: Double(item.created) / 1_000.0)
        let url = try resolveURL(inspectorUrl: item.inspectorUrl, deploymentUrl: item.url)

        return Deployment(
            id: item.uid,
            projectId: projectId,
            projectName: item.name,
            state: state,
            branch: branch,
            createdAt: createdAt,
            url: url,
            buildingAt: item.buildingAt.map { Date(timeIntervalSince1970: Double($0) / 1_000.0) },
            readyAt: item.ready.map { Date(timeIntervalSince1970: Double($0) / 1_000.0) },
            commit: item.meta?.commit
        )
    }

    private func resolveURL(inspectorUrl: String?, deploymentUrl: String?) throws -> URL {
        if let inspectorUrl, !inspectorUrl.isEmpty, let url = validatedHTTPSURL(from: inspectorUrl) {
            return url
        }
        if let deploymentUrl, !deploymentUrl.isEmpty {
            let normalized = deploymentUrl.contains("://")
                ? deploymentUrl
                : "https://\(deploymentUrl)"
            if let url = validatedHTTPSURL(from: normalized) {
                return url
            }
        }
        throw APIError.decodingFailed("Vercel deployment missing valid HTTPS URL")
    }

    private func validatedHTTPSURL(from raw: String) -> URL? {
        guard let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }
}

private struct TeamsResponse: Decodable, Sendable {
    let teams: [TeamDTO]
}

private struct TeamDTO: Decodable, Sendable {
    let id: String
    let name: String
}

private struct ProjectsResponse: Decodable, Sendable {
    let projects: [ProjectDTO]
}

private struct ProjectDTO: Decodable, Sendable {
    let id: String
    let name: String
}

private struct DeploymentsResponse: Decodable, Sendable {
    let deployments: [DeploymentDTO]
}

private struct DeploymentDTO: Decodable, Sendable {
    let uid: String
    let name: String
    let state: DeploymentState?
    let readyState: DeploymentState?
    let created: Int64
    let buildingAt: Int64?
    let ready: Int64?
    let url: String?
    let inspectorUrl: String?
    let target: String?
    let meta: DeploymentMetaDTO?
}

private struct BuildEventDTO: Decodable, Sendable {
    let created: Int64
    let payload: BuildEventPayloadDTO?

    var text: String { payload?.text ?? "" }
}

private struct BuildEventPayloadDTO: Decodable, Sendable {
    let text: String?
}

private struct UserResponse: Decodable, Sendable {
    let user: UserDTO
}

private struct UserDTO: Decodable, Sendable {
    let username: String
}

private struct DeploymentMetaDTO: Decodable, Sendable {
    let githubCommitRef: String?
    let gitlabCommitRef: String?
    let bitbucketCommitRef: String?
    let githubCommitMessage: String?
    let githubCommitAuthorName: String?
    let githubCommitSha: String?
    let gitlabCommitMessage: String?
    let gitlabCommitAuthorName: String?
    let gitlabCommitSha: String?
    let bitbucketCommitMessage: String?
    let bitbucketCommitAuthorName: String?
    let bitbucketCommitSha: String?

    var branch: String? {
        [githubCommitRef, gitlabCommitRef, bitbucketCommitRef]
            .compactMap { $0 }
            .first { !$0.isEmpty }
    }

    /// O primeiro provedor git que trouxer algum dado do commit.
    var commit: CommitInfo? {
        [
            CommitInfo(message: githubCommitMessage, author: githubCommitAuthorName, sha: githubCommitSha),
            CommitInfo(message: gitlabCommitMessage, author: gitlabCommitAuthorName, sha: gitlabCommitSha),
            CommitInfo(message: bitbucketCommitMessage, author: bitbucketCommitAuthorName, sha: bitbucketCommitSha)
        ].compactMap { $0 }.first
    }
}

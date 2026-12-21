import Foundation

protocol EASClientProtocol: Sendable {
    func fetchLogin(token: String) async throws -> String
    func fetchProjects(token: String) async throws -> [EASProject]
    func fetchBuilds(project: EASProject, token: String, limit: Int) async throws -> [EASBuild]
    func fetchPhotoURL(token: String) async -> String?
}

extension EASClientProtocol {
    func fetchPhotoURL(token: String) async -> String? { nil }
}

/// API GraphQL da Expo, só leitura. O token vai no cabeçalho, nunca na URL nem em log.
struct EASClient: EASClientProtocol {
    private static let endpoint = URL(string: "https://api.expo.dev/graphql")!

    private let api: APIClient

    init(httpClient: any HTTPClient = URLSession.shared) {
        api = APIClient(httpClient: httpClient)
    }

    func fetchLogin(token: String) async throws -> String {
        let data: ActorData = try await query(
            "query { meActor { ... on UserActor { username } } }",
            token: token
        )
        guard let username = data.meActor?.username else { throw APIError.unauthorized }
        return username
    }

    func fetchPhotoURL(token: String) async -> String? {
        let data: ActorData? = try? await query(
            "query { meActor { ... on UserActor { profilePhoto } } }",
            token: token
        )
        return data?.meActor?.profilePhoto.flatMap(Self.httpsURL)
    }

    /// Só `https` com host entra: a foto vai para o `AsyncImage` e para o UserDefaults.
    static func httpsURL(_ text: String) -> String? {
        guard let url = URL(string: text), url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false else { return nil }
        return text
    }

    func fetchProjects(token: String) async throws -> [EASProject] {
        // ponytail: até 50 apps por conta, sem paginar; paginar se alguém passar disso.
        let data: ActorData = try await query(
            "query { meActor { accounts { name appsPaginated(first: 50) { edges { node { id name slug } } } } } }",
            token: token
        )
        guard let accounts = data.meActor?.accounts else { throw APIError.unauthorized }
        return accounts.flatMap { account in
            account.appsPaginated.edges.map { edge in
                EASProject(id: edge.node.id, name: edge.node.name, slug: edge.node.slug, account: account.name)
            }
        }
    }

    func fetchBuilds(project: EASProject, token: String, limit: Int) async throws -> [EASBuild] {
        let data: AppData = try await query(
            """
            query($appId: String!, $limit: Int!) { app { byId(appId: $appId) { builds(offset: 0, limit: $limit) {
              id status platform buildProfile gitRef createdAt gitCommitMessage gitCommitHash
              initiatingActor { displayName }
            } } } }
            """,
            variables: ["appId": .string(project.id), "limit": .int(limit)],
            token: token
        )
        return data.app.byId.builds.compactMap { $0.build(of: project) }
    }

    private func query<T: Decodable & Sendable>(
        _ query: String,
        variables: [String: Variable] = [:],
        token: String
    ) async throws -> T {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(query: query, variables: variables))
        let response: Response<T> = try await api.send(request)
        // GraphQL responde 200 mesmo com erro: sem `data`, a consulta falhou.
        guard let data = response.data, response.errors?.isEmpty != false else {
            throw APIError.invalidResponse
        }
        return data
    }
}

private enum Variable: Encodable {
    case string(String)
    case int(Int)

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value): try container.encode(value)
        case let .int(value): try container.encode(value)
        }
    }
}

private struct Body: Encodable {
    let query: String
    let variables: [String: Variable]
}

private struct GraphQLError: Decodable, Sendable {
    let message: String
}

private struct Response<T: Decodable & Sendable>: Decodable, Sendable {
    let data: T?
    let errors: [GraphQLError]?
}

private struct ActorData: Decodable, Sendable {
    let meActor: MeActor?
}

private struct MeActor: Decodable, Sendable {
    let username: String?
    let profilePhoto: String?
    let accounts: [AccountNode]?
}

private struct AccountNode: Decodable, Sendable {
    let name: String
    let appsPaginated: AppConnection
}

private struct AppConnection: Decodable, Sendable {
    let edges: [AppEdge]
}

private struct AppEdge: Decodable, Sendable {
    let node: AppNode
}

private struct AppNode: Decodable, Sendable {
    let id: String
    let name: String
    let slug: String
}

private struct AppData: Decodable, Sendable {
    let app: AppQuery
}

private struct AppQuery: Decodable, Sendable {
    let byId: AppBuilds
}

private struct AppBuilds: Decodable, Sendable {
    let builds: [BuildNode]
}

private struct BuildNode: Decodable, Sendable {
    let id: String
    let status: String
    let platform: String
    let buildProfile: String?
    let gitRef: String?
    let createdAt: String
    let gitCommitMessage: String?
    let gitCommitHash: String?
    let initiatingActor: InitiatingActor?

    /// Build com data ilegível fica de fora da lista.
    func build(of project: EASProject) -> EASBuild? {
        let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        guard let date = (try? format.parse(createdAt)) ?? (try? Date.ISO8601FormatStyle().parse(createdAt))
        else { return nil }
        return EASBuild(
            id: id,
            project: project,
            profile: buildProfile,
            platform: platform,
            state: EASBuildState(rawValue: status) ?? .unknown,
            branch: gitRef?.replacingOccurrences(of: "refs/heads/", with: ""),
            createdAt: date,
            commit: CommitInfo(
                message: gitCommitMessage,
                author: initiatingActor?.displayName,
                sha: gitCommitHash
            )
        )
    }
}

private struct InitiatingActor: Decodable, Sendable {
    let displayName: String?
}

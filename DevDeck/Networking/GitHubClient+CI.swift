import Foundation

extension GitHubClient {
    /// Uma chamada GraphQL para todos os PRs: pela API REST seriam duas chamadas por PR.
    func fetchCIStates(nodeIds: [String], token: String) async throws -> [String: CIStatus] {
        let query = "query($ids:[ID!]!){nodes(ids:$ids){... on PullRequest{id "
            + "commits(last:1){nodes{commit{statusCheckRollup{state contexts(first:100){nodes{"
            + "... on CheckRun{status startedAt}}}}}}}}}}"
        var states: [String: CIStatus] = [:]
        for start in stride(from: 0, to: nodeIds.count, by: 100) {
            var request = try makeRequest(path: "/graphql", queryItems: [], token: token)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let ids = Array(nodeIds[start..<min(start + 100, nodeIds.count)])
            request.httpBody = try JSONEncoder().encode(CIQuery(query: query, variables: ["ids": ids]))
            let response: CIResponse = try await apiClient.send(request)
            for node in (response.data?.nodes ?? []).compactMap(\.self) {
                guard let id = node.id,
                      let rollup = node.commits?.nodes.first?.commit.statusCheckRollup else { continue }
                states[id] = Self.ciStatus(from: rollup)
            }
        }
        return states
    }

    private static func ciStatus(from rollup: CIResponse.Rollup) -> CIStatus {
        let state = ciState(from: rollup.state)
        guard state == .running else { return CIStatus(state: state) }
        // Só check runs têm `status`; status de commit antigo fica fora da conta.
        let runs = (rollup.contexts?.nodes ?? []).filter { $0.status != nil }
        let pending = runs.filter { $0.status != "COMPLETED" }
        let started = pending.compactMap(\.startedAt).compactMap { ISO8601DateFormatter().date(from: $0) }.min()
        let progress = runs.isEmpty ? nil : Double(runs.count - pending.count) / Double(runs.count)
        return CIStatus(state: state, startedAt: started, progress: progress)
    }

    private static func ciState(from raw: String) -> RowState {
        switch raw {
        case "SUCCESS": .ok
        case "FAILURE", "ERROR": .failed
        case "PENDING": .running
        case "EXPECTED": .queued
        default: .neutral
        }
    }
}

private struct CIQuery: Encodable, Sendable {
    let query: String
    let variables: [String: [String]]
}

private struct CIResponse: Decodable, Sendable {
    let data: Payload?

    struct Payload: Decodable, Sendable {
        let nodes: [Node?]
    }

    struct Node: Decodable, Sendable {
        let id: String?
        let commits: Commits?
    }

    struct Commits: Decodable, Sendable {
        let nodes: [CommitNode]
    }

    struct CommitNode: Decodable, Sendable {
        let commit: Commit
    }

    struct Commit: Decodable, Sendable {
        let statusCheckRollup: Rollup?
    }

    struct Rollup: Decodable, Sendable {
        let state: String
        let contexts: Contexts?
    }

    struct Contexts: Decodable, Sendable {
        let nodes: [Context]
    }

    struct Context: Decodable, Sendable {
        let status: String?
        let startedAt: String?
    }
}

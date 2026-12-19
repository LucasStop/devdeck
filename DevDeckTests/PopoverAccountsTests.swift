@testable import DevDeck
import Foundation
import Testing

/// Popover com várias contas (D07): rótulo no subtítulo e aviso por conta com erro.
@MainActor
@Suite("PopoverViewModel: várias contas")
struct PopoverAccountsTests {
    private static let now = Date(timeIntervalSince1970: 1_000)
    private static let workKey = KeychainAccount.token(for: TestAccounts.workVercel)
    private static let api = VercelProject(id: "prj_api", name: "api-pucpr")

    private static let tokens: [KeychainAccount: String] = [.vercel: "vercel-test", workKey: "work-vercel"]

    private static func makeModel(
        vercel: FakeVercelClient,
        accounts: [Account] = [TestAccounts.vercel, TestAccounts.workVercel]
    ) async -> PopoverViewModel {
        let settings = makeSettings(monitored: [project.id], accounts: accounts)
        settings.setSelection(AccountSelection(projectIds: [api.id]), for: TestAccounts.workVercel.id)
        let store = StatusStore(
            keychain: FakeKeychainStore(tokens),
            vercel: vercel,
            github: FakeGitHubClient(),
            settings: settings
        )
        await store.refresh()
        return PopoverViewModel(store: store, opener: FakeURLOpener(), now: now)
    }

    private static func details(_ section: SourceSection<DeploymentRow>) -> [String: String] {
        guard case let .rows(rows) = section else { return [:] }
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.detail) })
    }

    @Test("Com duas contas na Vercel, cada deploy mostra o rótulo da conta de origem")
    func labelShownWithTwoAccounts() async throws {
        let model = await Self.makeModel(vercel: FakeVercelClient(
            projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                Self.api.id: [try makeDeployment(
                    id: "d2", state: .ready, createdAt: 200, projectId: Self.api.id, projectName: Self.api.name
                )]
            ]
        ))

        let detail = Self.details(model.deploymentSection(matching: ""))

        #expect(detail["d1"]?.hasSuffix("Pessoal") == true)
        #expect(detail["d2"]?.hasSuffix("Trabalho") == true)
    }

    @Test("Com uma conta só, o subtítulo não mostra rótulo")
    func noLabelWithOneAccount() async throws {
        let model = await Self.makeModel(
            vercel: FakeVercelClient(
                projectsByToken: ["vercel-test": [project]],
                deploymentsByProject: [project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]]
            ),
            accounts: [TestAccounts.vercel]
        )

        let detail = Self.details(model.deploymentSection(matching: ""))

        #expect(detail["d1"]?.contains("Pessoal") == false)
    }

    @Test("Erro de uma conta vira aviso com o rótulo dela e a lista das outras continua")
    func oneAccountErrorIsAWarning() async throws {
        let model = await Self.makeModel(vercel: FakeVercelClient(
            projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
            failingTokens: ["work-vercel"],
            deploymentsByProject: [project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]]
        ))

        let warnings = model.accountWarnings(for: .vercel).map(\.text)

        #expect(warnings.count == 1)
        #expect(warnings.first?.hasPrefix("Trabalho: ") == true)
        #expect(Self.details(model.deploymentSection(matching: "")).keys.contains("d1"))
    }

    @Test("Se todas as contas falham, a seção mostra o erro e não há aviso duplicado")
    func allAccountsFailedShowsSectionError() async {
        let model = await Self.makeModel(vercel: FakeVercelClient(
            projectsByToken: ["vercel-test": [project], "work-vercel": [Self.api]],
            failingTokens: ["vercel-test", "work-vercel"]
        ))

        #expect(model.accountWarnings(for: .vercel).isEmpty)
        if case .failed = model.deploymentSection(matching: "") {
            // esperado: a seção carrega a mensagem de erro
        } else {
            Issue.record("a seção deveria mostrar o erro quando todas as contas falham")
        }
    }

    @Test("Aviso por org sem acesso: nomeia a org, diz o que fazer e não manda tentar de novo")
    func partialOrganizationWarning() async throws {
        let settings = makeSettings(repositories: ["acme/devdeck"], organizations: ["blocked-org"])
        let store = StatusStore(
            keychain: FakeKeychainStore([.github: "github-test"]),
            vercel: FakeVercelClient(),
            github: FakeGitHubClient(
                pullRequests: [try makePullRequest(id: 1, number: 1, repository: "acme/devdeck", role: .authored)],
                organizationErrors: ["blocked-org": APIError.accessDenied(reason: "SAML enforcement")]
            ),
            settings: settings
        )
        await store.refresh()
        let model = PopoverViewModel(store: store, opener: FakeURLOpener(), now: Self.now)

        let warnings = model.accountWarnings(for: .github).map(\.text)

        #expect(warnings.count == 1)
        #expect(warnings[0].hasPrefix("blocked-org: não deu para buscar (403)."))
        #expect(warnings[0].contains("Autorize o token"))
        #expect(warnings[0].contains("Tente de novo") == false)
        #expect(model.pullRequestCount == 1)
    }

    @Test("Mensagem de limite de taxa diz que o app tenta de novo sozinho")
    func rateLimitedTextShowsWait() {
        let text = SourceFailureMessage.partialText(scope: "acme", error: APIError.rateLimited(retryAfter: 42))

        #expect(text.contains("tenta de novo sozinho"))
    }
}

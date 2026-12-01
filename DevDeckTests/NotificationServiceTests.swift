@testable import DevDeck
import Foundation
import Testing
import UserNotifications

@MainActor
private final class FakeUserNotificationCenter: UserNotificationCentering {
    struct Posted: Equatable {
        let identifier: String
        let title: String
        let body: String
    }

    var status: UNAuthorizationStatus
    var grantOnRequest: Bool
    var requestError: (any Error)?
    var addError: (any Error)?

    private(set) var requestCalls = 0
    private(set) var lastRequestedOptions: UNAuthorizationOptions?
    private(set) var posted: [Posted] = []

    init(status: UNAuthorizationStatus = .notDetermined, grantOnRequest: Bool = true) {
        self.status = status
        self.grantOnRequest = grantOnRequest
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        requestCalls += 1
        lastRequestedOptions = options
        if let requestError { throw requestError }
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func add(identifier: String, title: String, body: String) async throws {
        if let addError { throw addError }
        posted.append(Posted(identifier: identifier, title: title, body: body))
    }
}

/// Cliente Vercel mutável para simular snapshots sucessivos em `StatusStore.refresh()`.
private actor MutableVercelClient: VercelClientProtocol {
    private var projectsByToken: [String: [VercelProject]]
    private var deploymentsByProject: [String: [Deployment]]
    private var failingTokens: Set<String>

    init(
        projectsByToken: [String: [VercelProject]],
        deploymentsByProject: [String: [Deployment]] = [:],
        failingTokens: Set<String> = []
    ) {
        self.projectsByToken = projectsByToken
        self.deploymentsByProject = deploymentsByProject
        self.failingTokens = failingTokens
    }

    func setDeployments(_ deployments: [String: [Deployment]], failingTokens: Set<String> = []) {
        deploymentsByProject = deployments
        self.failingTokens = failingTokens
    }

    func fetchTeams(token: String) async throws -> [VercelTeam] { [] }
    func fetchLogin(token: String) async throws -> String { "lucas" }

    func fetchProjects(token: String, teamId: String?) async throws -> [VercelProject] {
        if failingTokens.contains(token) { throw FakeFailure() }
        return projectsByToken[token] ?? []
    }

    func fetchDeployments(projectId: String, token: String, teamId: String?, limit: Int) async throws -> [Deployment] {
        if failingTokens.contains(token) { throw FakeFailure() }
        return deploymentsByProject[projectId] ?? []
    }

    func fetchBuildEvents(deploymentId: String, token: String, teamId: String?) async throws -> [BuildLogEvent] { [] }
}

@MainActor
@Suite("NotificationService")
struct NotificationServiceTests {
    @Test("Pede permissão no primeiro uso e posta notificação com projeto e branch")
    func requestsPermissionOnFirstUseAndPosts() async throws {
        let center = FakeUserNotificationCenter(status: .notDetermined, grantOnRequest: true)
        let service = NotificationService(center: center)
        let deployment = try makeDeployment(
            id: "dpl_fail_1",
            state: .error,
            createdAt: 100,
            projectName: "site-pucpr",
            branch: "feat/login"
        )

        await service.notifyDeployFailed(deployment)

        #expect(center.requestCalls == 1)
        #expect(center.lastRequestedOptions == [.alert, .sound])
        #expect(center.posted == [
            .init(identifier: "dpl_fail_1", title: "Deploy falhou", body: "site-pucpr · feat/login")
        ])
    }

    @Test("Não pede permissão novamente quando já autorizado")
    func skipsRequestWhenAlreadyAuthorized() async throws {
        let center = FakeUserNotificationCenter(status: .authorized)
        let service = NotificationService(center: center)
        let deployment = try makeDeployment(id: "dpl_fail_2", state: .error, createdAt: 100, branch: "main")

        await service.notifyDeployFailed(deployment)

        #expect(center.requestCalls == 0)
        #expect(center.posted.count == 1)
    }

    @Test("Permissão negada no prompt não posta nem falha")
    func deniedOnPromptDoesNotPost() async throws {
        let center = FakeUserNotificationCenter(status: .notDetermined, grantOnRequest: false)
        let service = NotificationService(center: center)
        let deployment = try makeDeployment(id: "dpl_fail_3", state: .error, createdAt: 100)

        await service.notifyDeployFailed(deployment)

        #expect(center.requestCalls == 1)
        #expect(center.posted.isEmpty)
    }

    @Test("Permissão já negada não repede permissão e não falha")
    func alreadyDeniedDoesNothing() async throws {
        let center = FakeUserNotificationCenter(status: .denied)
        let service = NotificationService(center: center)
        let deployment = try makeDeployment(id: "dpl_fail_4", state: .error, createdAt: 100)

        await service.notifyDeployFailed(deployment)

        #expect(center.requestCalls == 0)
        #expect(center.posted.isEmpty)
    }

    @Test("Erro ao pedir permissão ou postar notificação não quebra o fluxo")
    func systemErrorsAreSwallowed() async throws {
        let requestFailCenter = FakeUserNotificationCenter(status: .notDetermined)
        requestFailCenter.requestError = FakeFailure()
        let service1 = NotificationService(center: requestFailCenter)
        let deployment = try makeDeployment(id: "dpl_fail_5", state: .error, createdAt: 100)

        await service1.notifyDeployFailed(deployment)
        #expect(requestFailCenter.posted.isEmpty)

        let addFailCenter = FakeUserNotificationCenter(status: .authorized)
        addFailCenter.addError = FakeFailure()
        let service2 = NotificationService(center: addFailCenter)

        await service2.notifyDeployFailed(deployment)
        #expect(addFailCenter.posted.isEmpty)
    }
}

@MainActor
@Suite("StatusStore: notificações de falha")
struct StatusStoreNotificationTests {
    private static let api = VercelProject(id: "prj_api", name: "api-pucpr")
    private static let workVercelKey = KeychainAccount.token(for: TestAccounts.workVercel)

    private static func makeStore(
        tokens: [KeychainAccount: String] = [.vercel: "vercel-test"],
        vercel: MutableVercelClient,
        settings: SettingsStore,
        notifications: FakeNotificationService
    ) -> StatusStore {
        StatusStore(
            keychain: FakeKeychainStore(tokens),
            vercel: vercel,
            github: FakeGitHubClient(),
            settings: settings,
            notifications: notifications
        )
    }

    @Test("Primeiro refresh é só baseline e não notifica deploy que já estava em falha")
    func firstRefreshIsBaselineOnly() async throws {
        let vercel = MutableVercelClient(
            projectsByToken: ["vercel-test": [project]],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .error, createdAt: 100, branch: "main")]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(
            vercel: vercel,
            settings: makeSettings(monitored: [project.id]),
            notifications: notifications
        )

        await store.refresh()

        #expect(store.status == .failed)
        #expect(notifications.notifiedDeployments.isEmpty)
    }

    @Test("Notifica quando deploy entra em falha após o baseline com projeto e branch")
    func notifiesWhenDeployTransitionsToError() async throws {
        let vercel = MutableVercelClient(
            projectsByToken: ["vercel-test": [project]],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .building, createdAt: 100, branch: "feat/pay")]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(
            vercel: vercel,
            settings: makeSettings(monitored: [project.id]),
            notifications: notifications
        )

        await store.refresh()
        #expect(notifications.notifiedDeployments.isEmpty)

        await vercel.setDeployments([
            project.id: [try makeDeployment(id: "d1", state: .error, createdAt: 100, branch: "feat/pay")]
        ])
        await store.refresh()

        #expect(notifications.notifiedDeployments.count == 1)
        #expect(notifications.notifiedDeployments.first?.id == "d1")
        #expect(notifications.notifiedDeployments.first?.projectName == project.name)
        #expect(notifications.notifiedDeployments.first?.branch == "feat/pay")
    }

    @Test("Deduplica por deploy ID na sessão, mesmo em refreshes seguidos ou após sumir e voltar")
    func deduplicatesByDeploymentIdAcrossSession() async throws {
        let vercel = MutableVercelClient(
            projectsByToken: ["vercel-test": [project]],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(
            vercel: vercel,
            settings: makeSettings(monitored: [project.id]),
            notifications: notifications
        )

        await store.refresh()

        let failed = try makeDeployment(id: "d2", state: .error, createdAt: 200, branch: "fix/bug")
        await vercel.setDeployments([project.id: [failed]])
        await store.refresh()
        await store.refresh()

        // Some em um refresh (ex.: falha temporária) e volta no seguinte.
        await vercel.setDeployments([project.id: []])
        await store.refresh()
        await vercel.setDeployments([project.id: [failed]])
        await store.refresh()

        #expect(notifications.notifiedDeployments.map(\.id) == ["d2"])
    }

    @Test("Respeita toggle notifyOnFailure desligado e não notifica retroativamente ao religar")
    func respectsNotifyOnFailureToggle() async throws {
        let settings = makeSettings(monitored: [project.id])
        settings.notifyOnFailure = false
        let vercel = MutableVercelClient(
            projectsByToken: ["vercel-test": [project]],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .building, createdAt: 100)]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(vercel: vercel, settings: settings, notifications: notifications)

        await store.refresh()

        // Falha com toggle desligado: não notifica.
        await vercel.setDeployments([
            project.id: [try makeDeployment(id: "d1", state: .error, createdAt: 100)]
        ])
        await store.refresh()
        #expect(notifications.notifiedDeployments.isEmpty)

        // Religa o toggle: d1 já estava falho, só d2 novo notifica.
        settings.notifyOnFailure = true
        await vercel.setDeployments([
            project.id: [
                try makeDeployment(id: "d1", state: .error, createdAt: 100),
                try makeDeployment(id: "d2", state: .error, createdAt: 200, branch: "hotfix")
            ]
        ])
        await store.refresh()

        #expect(notifications.notifiedDeployments.map(\.id) == ["d2"])
    }

    @Test("Várias contas: notifica falhas de cada conta e deduplica deploy compartilhado")
    func multipleAccountsNotifyAndDeduplicateSharedDeploy() async throws {
        let settings = makeSettings(monitored: [project.id], accounts: [TestAccounts.vercel, TestAccounts.workVercel])
        settings.setSelection(AccountSelection(projectIds: [project.id, Self.api.id]), for: TestAccounts.workVercel.id)
        let vercel = MutableVercelClient(
            projectsByToken: [
                "vercel-test": [project],
                "work-vercel": [project, Self.api]
            ],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d_shared", state: .building, createdAt: 100, branch: "main")],
                Self.api.id: [try makeDeployment(
                    id: "d_work", state: .building, createdAt: 100, projectId: Self.api.id,
                    projectName: Self.api.name, branch: "release"
                )]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(
            tokens: [.vercel: "vercel-test", Self.workVercelKey: "work-vercel"],
            vercel: vercel,
            settings: settings,
            notifications: notifications
        )

        await store.refresh()
        #expect(notifications.notifiedDeployments.isEmpty)

        await vercel.setDeployments([
            project.id: [try makeDeployment(id: "d_shared", state: .error, createdAt: 100, branch: "main")],
            Self.api.id: [try makeDeployment(
                id: "d_work", state: .error, createdAt: 100, projectId: Self.api.id,
                projectName: Self.api.name, branch: "release"
            )]
        ])
        await store.refresh()

        #expect(notifications.notifiedDeployments.map(\.id) == ["d_shared", "d_work"])
    }

    @Test("Várias contas: erro de rede em uma conta não impede notificação de falha na outra")
    func oneAccountErrorDoesNotBlockOtherAccountNotification() async throws {
        let settings = makeSettings(monitored: [project.id], accounts: [TestAccounts.vercel, TestAccounts.workVercel])
        settings.setSelection(AccountSelection(projectIds: [Self.api.id]), for: TestAccounts.workVercel.id)
        let vercel = MutableVercelClient(
            projectsByToken: [
                "vercel-test": [project],
                "work-vercel": [Self.api]
            ],
            deploymentsByProject: [
                project.id: [try makeDeployment(id: "d1", state: .ready, createdAt: 100)],
                Self.api.id: [try makeDeployment(
                    id: "d2", state: .building, createdAt: 100, projectId: Self.api.id, projectName: Self.api.name
                )]
            ]
        )
        let notifications = FakeNotificationService()
        let store = Self.makeStore(
            tokens: [.vercel: "vercel-test", Self.workVercelKey: "work-vercel"],
            vercel: vercel,
            settings: settings,
            notifications: notifications
        )

        await store.refresh()

        await vercel.setDeployments(
            [
                Self.api.id: [try makeDeployment(
                    id: "d2", state: .error, createdAt: 100, projectId: Self.api.id,
                    projectName: Self.api.name, branch: "staging"
                )]
            ],
            failingTokens: ["vercel-test"]
        )
        await store.refresh()

        #expect(notifications.notifiedDeployments.map(\.id) == ["d2"])
        #expect(notifications.notifiedDeployments.first?.projectName == Self.api.name)
        #expect(notifications.notifiedDeployments.first?.branch == "staging")
    }
}

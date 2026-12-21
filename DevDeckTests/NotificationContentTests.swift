@testable import DevDeck
import Foundation
import Testing
import UserNotifications

/// D05 v2: conteúdo da notificação de falha, toque nos botões e silenciar projeto.
@MainActor
@Suite("Notificação de falha: commit, autor e ações")
struct NotificationContentTests {
    private let commit = CommitInfo(message: "fix: corrige o link do rodapé", author: "Ana Souza", sha: "3a1f9c2d8e7b")

    private func posted(deployment: Deployment) async -> NotificationContent? {
        let center = FakeUserNotificationCenter(status: .authorized)
        await NotificationService(center: center).notifyDeployFailed(deployment)
        return center.contents.first
    }

    @Test("Commit só guarda a primeira linha, o sha curto e some quando vazio")
    func commitInfoCleansFields() {
        let info = CommitInfo(message: "  titulo\n\ncorpo ", author: " Ana ", sha: "3a1f9c2d8e7b")
        #expect(info == CommitInfo(message: "titulo", author: "Ana", sha: "3a1f9c2"))
        #expect(info?.summary == "titulo (3a1f9c2)")
        #expect(CommitInfo(message: nil, author: nil, sha: "  ") == nil)
        #expect(CommitInfo(message: nil, author: "Ana", sha: nil)?.summary == nil)
    }

    @Test("Deploy com commit mostra projeto, branch, autor e mensagem")
    func deployWithCommit() async throws {
        var deployment = try makeDeployment(id: "d1", state: .error, createdAt: 1, projectName: "site", branch: "main")
        deployment.commit = commit

        let content = await posted(deployment: deployment)

        #expect(content?.title == "Deploy falhou · site")
        #expect(content?.subtitle == "main · Ana Souza")
        #expect(content?.body == "fix: corrige o link do rodapé (3a1f9c2)")
        #expect(content?.url == deployment.url)
        #expect(content?.project == .vercel(id: deployment.projectId, name: "site"))
        #expect(content?.kind.openTitle == "Abrir logs")
    }

    @Test("Deploy sem commit cai no texto de antes")
    func deployWithoutCommit() async throws {
        let deployment = try makeDeployment(id: "d2", state: .error, createdAt: 1, projectName: "site", branch: "main")

        let content = await posted(deployment: deployment)

        #expect(content?.title == "Deploy falhou")
        #expect(content?.subtitle == nil)
        #expect(content?.body == "site · main")
    }

    @Test("Build do EAS com e sem commit")
    func easBuild() async {
        let project = EASProject(id: "app_1", name: "app-mobile", slug: "app-mobile", account: "acme")
        var build = EASBuild(
            id: "b1", project: project, profile: "production", platform: "IOS",
            state: .errored, branch: "main", createdAt: Date(timeIntervalSince1970: 1)
        )
        let center = FakeUserNotificationCenter(status: .authorized)
        let service = NotificationService(center: center)

        await service.notifyBuildFailed(build)
        build.commit = commit
        await service.notifyBuildFailed(build)

        let plain = center.contents[0], rich = center.contents[1]
        #expect(plain.title == "Build falhou")
        #expect(plain.subtitle == nil)
        #expect(rich.title == "Build falhou · app-mobile")
        #expect(rich.subtitle == "production · iOS · Ana Souza")
        #expect(rich.body == "fix: corrige o link do rodapé (3a1f9c2)")
        #expect(rich.kind.openTitle == "Abrir build")
        #expect(rich.project == .eas(id: "app_1", name: "app-mobile"))
    }

    @Test("Toque no banner e Abrir abrem a página; Silenciar silencia; dispensar não faz nada")
    func responseMapping() {
        let info = ["url": "https://example.test/logs", "muteKey": "vercel:prj_1", "muteName": "site (Vercel)"]
        let url = URL(string: "https://example.test/logs")!

        let make = { (action: String, info: [String: String]) in
            NotificationResponse.make(actionIdentifier: action, userInfo: info)
        }
        let muted = MutedProject(key: "vercel:prj_1", name: "site (Vercel)")

        #expect(make(UNNotificationDefaultActionIdentifier, info) == .open(url))
        #expect(make(NotificationResponse.openActionID, info) == .open(url))
        #expect(make(NotificationResponse.muteActionID, info) == .mute(muted))
        #expect(make(UNNotificationDismissActionIdentifier, info) == nil)
        #expect(make(NotificationResponse.muteActionID, [:]) == nil)
    }

    @Test("O responder abre a URL e silencia o projeto nas preferências")
    func responderActs() {
        let settings = makeSettings()
        var opened: [URL] = []
        let responder = NotificationResponder(settings: settings) { opened.append($0) }
        let url = URL(string: "https://example.test/logs")!
        let project = MutedProject.vercel(id: "prj_1", name: "site")

        responder.handle(.open(url))
        responder.handle(.mute(project))
        responder.handle(.mute(project))

        #expect(opened == [url])
        #expect(settings.mutedProjects == [project])
    }

    @Test("Projeto silenciado não gera aviso nem some do popover")
    func mutedProjectIsNotNotified() async throws {
        let settings = makeSettings(monitored: [project.id])
        settings.mute(.vercel(id: project.id, name: project.name))
        let notifications = FakeNotificationService()
        let failed = try makeDeployment(id: "d1", state: .error, createdAt: 100)
        let store = StatusStore(
            keychain: FakeKeychainStore([.vercel: "vercel-test"]),
            vercel: FakeVercelClient(projects: [project], deploymentsByProject: [project.id: [failed]]),
            github: FakeGitHubClient(),
            settings: settings,
            notifications: notifications
        )

        await store.refresh()
        await store.refresh()

        #expect(notifications.notifiedDeployments.isEmpty)
        #expect(store.deployments.map(\.id) == ["d1"])
    }
}

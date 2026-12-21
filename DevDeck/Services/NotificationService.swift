import Foundation
import OSLog
import UserNotifications

/// Dispara notificações nativas de falha de deploy. Atrás de protocolo para trocar por fake nos testes.
@MainActor
protocol NotificationPosting {
    func notifyDeployFailed(_ deployment: Deployment) async
    func notifyBuildFailed(_ build: EASBuild) async
}

/// Implementação nula usada como padrão em testes que não verificam notificações.
@MainActor
struct NoopNotificationService: NotificationPosting {
    func notifyDeployFailed(_ deployment: Deployment) async {}
    func notifyBuildFailed(_ build: EASBuild) async {}
}

/// O que uma notificação de falha mostra e carrega (D05 v2).
struct NotificationContent: Equatable, Sendable {
    enum Kind: String, Sendable {
        case deploy = "devdeck.failure.deploy"
        case build = "devdeck.failure.build"

        var openTitle: String { self == .deploy ? "Abrir logs" : "Abrir build" }
    }

    let kind: Kind
    let identifier: String
    let title: String
    let subtitle: String?
    let body: String
    let url: URL
    let project: MutedProject
}

/// O que o toque no banner ou num botão pede ao app.
enum NotificationResponse: Equatable {
    case open(URL)
    case mute(MutedProject)

    static let openActionID = "devdeck.open"
    static let muteActionID = "devdeck.mute"

    /// Toque no banner e "Abrir" abrem a página; "Silenciar projeto" silencia; dispensar não faz nada.
    static func make(actionIdentifier: String, userInfo: [String: String]) -> NotificationResponse? {
        switch actionIdentifier {
        case UNNotificationDefaultActionIdentifier, openActionID:
            return userInfo["url"].flatMap(URL.init(string:)).map(NotificationResponse.open)
        case muteActionID:
            guard let key = userInfo["muteKey"], let name = userInfo["muteName"] else { return nil }
            return .mute(MutedProject(key: key, name: name))
        default:
            return nil
        }
    }
}

/// Encapsula `UNUserNotificationCenter` atrás de protocolo para testar `NotificationService` sem banner real.
@MainActor
protocol UserNotificationCentering {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ content: NotificationContent) async throws
}

/// Acesso real ao `UNUserNotificationCenter`. Só toca `.current()` sob demanda (nunca no `init`).
@MainActor
struct SystemUserNotificationCenter: UserNotificationCentering {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: options)
    }

    func add(_ content: NotificationContent) async throws {
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories(Self.categories)
        let payload = UNMutableNotificationContent()
        payload.title = content.title
        payload.subtitle = content.subtitle ?? ""
        payload.body = content.body
        payload.sound = .default
        payload.categoryIdentifier = content.kind.rawValue
        payload.userInfo = [
            "url": content.url.absoluteString,
            "muteKey": content.project.key,
            "muteName": content.project.name
        ]
        try await center.add(UNNotificationRequest(identifier: content.identifier, content: payload, trigger: nil))
    }

    private static var categories: Set<UNNotificationCategory> {
        [NotificationContent.Kind.deploy, .build].reduce(into: []) { result, kind in
            result.insert(UNNotificationCategory(
                identifier: kind.rawValue,
                actions: [
                    UNNotificationAction(identifier: NotificationResponse.openActionID, title: kind.openTitle),
                    UNNotificationAction(identifier: NotificationResponse.muteActionID, title: "Silenciar projeto")
                ],
                intentIdentifiers: []
            ))
        }
    }
}

/// Envia notificação nativa via `UserNotifications` quando um deploy ou build falha.
/// Pede permissão no primeiro uso; permissão negada ou erro do sistema nunca quebram o app.
@MainActor
final class NotificationService: NotificationPosting {
    private static let logger = Logger(subsystem: "com.lucasstopinski.devdeck.app", category: "notifications")

    private let center: any UserNotificationCentering

    init(center: any UserNotificationCentering = SystemUserNotificationCenter()) {
        self.center = center
    }

    func notifyDeployFailed(_ deployment: Deployment) async {
        let place = "\(deployment.projectName) · \(deployment.branch)"
        let commit = deployment.commit
        await post(NotificationContent(
            kind: .deploy,
            identifier: deployment.id,
            title: commit == nil ? "Deploy falhou" : "Deploy falhou · \(deployment.projectName)",
            subtitle: commit.map { [deployment.branch, $0.author].compactMap(\.self).joined(separator: " · ") },
            body: commit?.summary ?? place,
            url: deployment.url,
            project: .vercel(id: deployment.projectId, name: deployment.projectName)
        ))
    }

    func notifyBuildFailed(_ build: EASBuild) async {
        let parts = [build.project.name, build.profile, EASPresentation.platform(build.platform)]
        let commit = build.commit
        let details = [build.profile, EASPresentation.platform(build.platform), commit?.author]
        await post(NotificationContent(
            kind: .build,
            identifier: build.id,
            title: commit == nil ? "Build falhou" : "Build falhou · \(build.project.name)",
            subtitle: commit == nil ? nil : details.compactMap(\.self).joined(separator: " · "),
            body: commit?.summary ?? parts.compactMap(\.self).joined(separator: " · "),
            url: build.url,
            project: .eas(id: build.project.id, name: build.project.name)
        ))
    }

    private func post(_ content: NotificationContent) async {
        guard await ensureAuthorized() else { return }
        do {
            try await center.add(content)
        } catch {
            Self.logger.error("Failed to post failure notification: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func ensureAuthorized() async -> Bool {
        let status = await center.authorizationStatus()
        switch status {
        case .authorized, .provisional:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                Self.logger.error(
                    "Failed to request notification authorization: \(error.localizedDescription, privacy: .public)"
                )
                return false
            }
        case .denied:
            return false
        @unknown default:
            return false
        }
    }
}

/// Detecta itens (deploys ou builds) que entram em falha entre refreshes, com baseline no primeiro refresh
/// e dedup por ID na sessão.
struct DeployFailureTracker: Sendable {
    private var hasBaseline = false
    private var seenFailedIds: Set<String> = []

    /// Registra o snapshot atual e devolve os deploys novos em `.error` (vazio no primeiro refresh).
    mutating func record(_ deployments: [Deployment]) -> [Deployment] {
        record(deployments) { $0.state == .error }
    }

    mutating func record<Item: Identifiable>(
        _ items: [Item],
        isFailed: (Item) -> Bool
    ) -> [Item] where Item.ID == String {
        let failed = items.filter(isFailed)

        guard hasBaseline else {
            hasBaseline = true
            seenFailedIds.formUnion(failed.map(\.id))
            return []
        }

        return failed.filter { seenFailedIds.insert($0.id).inserted }
    }
}

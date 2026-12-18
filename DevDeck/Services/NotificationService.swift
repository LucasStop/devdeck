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

/// Encapsula `UNUserNotificationCenter` atrás de protocolo para testar `NotificationService` sem banner real.
@MainActor
protocol UserNotificationCentering {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(identifier: String, title: String, body: String) async throws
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

    func add(identifier: String, title: String, body: String) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }
}

/// Envia notificação nativa via `UserNotifications` quando um deploy falha.
/// Pede permissão no primeiro uso; permissão negada ou erro do sistema nunca quebram o app.
@MainActor
final class NotificationService: NotificationPosting {
    private static let logger = Logger(subsystem: "com.lucasstopinski.devdeck.app", category: "notifications")

    private let center: any UserNotificationCentering

    init(center: any UserNotificationCentering = SystemUserNotificationCenter()) {
        self.center = center
    }

    func notifyDeployFailed(_ deployment: Deployment) async {
        await post(
            identifier: deployment.id,
            title: "Deploy falhou",
            body: "\(deployment.projectName) · \(deployment.branch)"
        )
    }

    func notifyBuildFailed(_ build: EASBuild) async {
        let parts = [build.project.name, build.profile, EASPresentation.platform(build.platform)]
        await post(identifier: build.id, title: "Build falhou", body: parts.compactMap(\.self).joined(separator: " · "))
    }

    private func post(identifier: String, title: String, body: String) async {
        guard await ensureAuthorized() else { return }
        do {
            try await center.add(identifier: identifier, title: title, body: body)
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

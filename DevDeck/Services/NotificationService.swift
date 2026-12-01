import Foundation
import OSLog
import UserNotifications

/// Dispara notificações nativas de falha de deploy. Atrás de protocolo para trocar por fake nos testes.
@MainActor
protocol NotificationPosting {
    func notifyDeployFailed(_ deployment: Deployment) async
}

/// Implementação nula usada como padrão em testes que não verificam notificações.
@MainActor
struct NoopNotificationService: NotificationPosting {
    func notifyDeployFailed(_ deployment: Deployment) async {}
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
        guard await ensureAuthorized() else { return }
        let title = "Deploy falhou"
        let body = "\(deployment.projectName) · \(deployment.branch)"
        do {
            try await center.add(identifier: deployment.id, title: title, body: body)
        } catch {
            Self.logger.error("Failed to post deploy notification: \(error.localizedDescription, privacy: .public)")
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

/// Detecta deploys que entram em falha entre refreshes, com baseline no primeiro refresh e dedup por ID na sessão.
struct DeployFailureTracker: Sendable {
    private var hasBaseline = false
    private var seenFailedIds: Set<String> = []

    /// Registra o snapshot atual e devolve os deploys novos em `.error` (vazio no primeiro refresh).
    mutating func record(_ deployments: [Deployment]) -> [Deployment] {
        let failed = deployments.filter { $0.state == .error }

        guard hasBaseline else {
            hasBaseline = true
            seenFailedIds.formUnion(failed.map(\.id))
            return []
        }

        var newlyFailed: [Deployment] = []
        for deployment in failed where seenFailedIds.insert(deployment.id).inserted {
            newlyFailed.append(deployment)
        }
        return newlyFailed
    }
}

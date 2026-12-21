import AppKit
import UserNotifications

/// Trata o que o usuário faz numa notificação de falha: tocar abre a página, "Silenciar projeto" silencia.
/// Também deixa o banner aparecer com o app em primeiro plano (o popover aberto).
@MainActor
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    private let settings: SettingsStore
    private let openURL: @MainActor (URL) -> Void

    init(settings: SettingsStore, openURL: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        self.settings = settings
        self.openURL = openURL
        super.init()
    }

    /// Fora de testes e de previews, o app passa a receber os toques.
    func install() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil, environment["XCODE_RUNNING_FOR_PREVIEWS"] == nil
        else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func handle(_ response: NotificationResponse) {
        switch response {
        case let .open(url): openURL(url)
        case let .mute(project): settings.mute(project)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let action = response.actionIdentifier
        let info = response.notification.request.content.userInfo.reduce(into: [String: String]()) { result, pair in
            if let key = pair.key as? String, let value = pair.value as? String { result[key] = value }
        }
        guard let parsed = NotificationResponse.make(actionIdentifier: action, userInfo: info) else { return }
        await handle(parsed)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

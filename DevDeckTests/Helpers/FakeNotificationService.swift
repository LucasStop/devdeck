@testable import DevDeck
import Foundation

@MainActor
final class FakeNotificationService: NotificationPosting {
    private(set) var notifiedDeployments: [Deployment] = []

    func notifyDeployFailed(_ deployment: Deployment) async {
        notifiedDeployments.append(deployment)
    }
}

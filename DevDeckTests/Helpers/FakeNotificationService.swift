@testable import DevDeck
import Foundation

@MainActor
final class FakeNotificationService: NotificationPosting {
    private(set) var notifiedDeployments: [Deployment] = []

    func notifyDeployFailed(_ deployment: Deployment) async {
        notifiedDeployments.append(deployment)
    }

    private(set) var notifiedBuilds: [EASBuild] = []

    func notifyBuildFailed(_ build: EASBuild) async {
        notifiedBuilds.append(build)
    }
}

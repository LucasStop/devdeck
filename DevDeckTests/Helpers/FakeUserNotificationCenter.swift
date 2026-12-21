@testable import DevDeck
import Foundation
import UserNotifications

@MainActor
final class FakeUserNotificationCenter: UserNotificationCentering {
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
    private(set) var contents: [NotificationContent] = []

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

    func add(_ content: NotificationContent) async throws {
        if let addError { throw addError }
        posted.append(Posted(identifier: content.identifier, title: content.title, body: content.body))
        contents.append(content)
    }
}

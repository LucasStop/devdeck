@testable import DevDeck
import Foundation

final class FakeKeychainStore: KeychainStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [KeychainAccount: String]

    init(_ tokens: [KeychainAccount: String] = [:]) {
        storage = tokens
    }

    func save(_ token: String, for account: KeychainAccount) throws {
        lock.withLock {
            storage[account] = token
        }
    }

    func read(for account: KeychainAccount) throws -> String? {
        lock.withLock {
            storage[account]
        }
    }

    func delete(for account: KeychainAccount) throws {
        lock.withLock {
            _ = storage.removeValue(forKey: account)
        }
    }
}

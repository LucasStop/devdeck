@testable import DevDeck
import Foundation

final class FakeKeychainStore: KeychainStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [KeychainAccount: String]
    /// Chaves cuja leitura falha, para testar erro do Keychain sem apagar os outros tokens.
    private let failingReads: Set<KeychainAccount>

    init(_ tokens: [KeychainAccount: String] = [:], failingReads: Set<KeychainAccount> = []) {
        storage = tokens
        self.failingReads = failingReads
    }

    func save(_ token: String, for account: KeychainAccount) throws {
        lock.withLock {
            storage[account] = token
        }
    }

    func read(for account: KeychainAccount) throws -> String? {
        if failingReads.contains(account) { throw FakeFailure() }
        return lock.withLock {
            storage[account]
        }
    }

    func delete(for account: KeychainAccount) throws {
        lock.withLock {
            _ = storage.removeValue(forKey: account)
        }
    }
}

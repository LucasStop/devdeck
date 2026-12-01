@testable import DevDeck
import Foundation
import Security
import Testing

private final class FakeKeychainStore: KeychainStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [KeychainAccount: String] = [:]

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

private final class FakeSecBackend: @unchecked Sendable {
    struct Entry {
        var data: Data
        var accessible: String?
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    var forcedAddStatus: OSStatus?
    var forcedCopyStatus: OSStatus?
    var forcedUpdateStatus: OSStatus?
    var forcedDeleteStatus: OSStatus?
    var rawReadDataOverride: Data?

    var operations: KeychainSecOperations {
        KeychainSecOperations(
            add: { [self] query in add(query) },
            copyMatching: { [self] query in copyMatching(query) },
            update: { [self] query, attributes in update(query, attributes) },
            delete: { [self] query in delete(query) }
        )
    }

    func entry(service: String, account: KeychainAccount) -> Entry? {
        lock.withLock {
            entries[key(service: service, account: account.rawValue)]
        }
    }

    private func add(_ query: CFDictionary) -> OSStatus {
        lock.withLock {
            if let forcedAddStatus {
                return forcedAddStatus
            }
            guard
                let dict = query as? [String: Any],
                (dict[kSecClass as String] as? String) == (kSecClassGenericPassword as String),
                let service = dict[kSecAttrService as String] as? String,
                let account = dict[kSecAttrAccount as String] as? String,
                let data = dict[kSecValueData as String] as? Data
            else {
                return errSecParam
            }
            let entryKey = key(service: service, account: account)
            if entries[entryKey] != nil {
                return errSecDuplicateItem
            }
            entries[entryKey] = Entry(
                data: data,
                accessible: dict[kSecAttrAccessible as String] as? String
            )
            return errSecSuccess
        }
    }

    private func copyMatching(_ query: CFDictionary) -> (OSStatus, Data?) {
        lock.withLock {
            if let forcedCopyStatus {
                return (forcedCopyStatus, nil)
            }
            if let rawReadDataOverride {
                return (errSecSuccess, rawReadDataOverride)
            }
            guard
                let dict = query as? [String: Any],
                (dict[kSecClass as String] as? String) == (kSecClassGenericPassword as String),
                (dict[kSecReturnData as String] as? Bool) == true,
                (dict[kSecMatchLimit as String] as? String) == (kSecMatchLimitOne as String),
                let service = dict[kSecAttrService as String] as? String,
                let account = dict[kSecAttrAccount as String] as? String
            else {
                return (errSecParam, nil)
            }
            guard let entry = entries[key(service: service, account: account)] else {
                return (errSecItemNotFound, nil)
            }
            return (errSecSuccess, entry.data)
        }
    }

    private func update(_ query: CFDictionary, _ attributes: CFDictionary) -> OSStatus {
        lock.withLock {
            if let forcedUpdateStatus {
                return forcedUpdateStatus
            }
            guard
                let queryDict = query as? [String: Any],
                let attrDict = attributes as? [String: Any],
                (queryDict[kSecClass as String] as? String) == (kSecClassGenericPassword as String),
                let service = queryDict[kSecAttrService as String] as? String,
                let account = queryDict[kSecAttrAccount as String] as? String,
                let data = attrDict[kSecValueData as String] as? Data
            else {
                return errSecParam
            }
            let entryKey = key(service: service, account: account)
            guard entries[entryKey] != nil else {
                return errSecItemNotFound
            }
            entries[entryKey] = Entry(
                data: data,
                accessible: attrDict[kSecAttrAccessible as String] as? String
            )
            return errSecSuccess
        }
    }

    private func delete(_ query: CFDictionary) -> OSStatus {
        lock.withLock {
            if let forcedDeleteStatus {
                return forcedDeleteStatus
            }
            guard
                let dict = query as? [String: Any],
                (dict[kSecClass as String] as? String) == (kSecClassGenericPassword as String),
                let service = dict[kSecAttrService as String] as? String,
                let account = dict[kSecAttrAccount as String] as? String
            else {
                return errSecParam
            }
            let entryKey = key(service: service, account: account)
            guard entries.removeValue(forKey: entryKey) != nil else {
                return errSecItemNotFound
            }
            return errSecSuccess
        }
    }

    private func key(service: String, account: String) -> String {
        "\(service)::\(account)"
    }
}

@Suite("KeychainStore")
struct KeychainStoreTests {
    @Test("Fake store saves, reads, updates, and deletes GitHub and Vercel tokens independently")
    func fakeStoreRoundTrip() throws {
        let store: any KeychainStore = FakeKeychainStore()

        #expect(try store.read(for: .github) == nil)
        #expect(try store.read(for: .vercel) == nil)

        try store.save("test-github-credential", for: .github)
        try store.save("test-vercel-credential", for: .vercel)

        #expect(try store.read(for: .github) == "test-github-credential")
        #expect(try store.read(for: .vercel) == "test-vercel-credential")

        try store.save("updated-github-credential", for: .github)
        #expect(try store.read(for: .github) == "updated-github-credential")
        #expect(try store.read(for: .vercel) == "test-vercel-credential")

        try store.delete(for: .github)
        #expect(try store.read(for: .github) == nil)
        #expect(try store.read(for: .vercel) == "test-vercel-credential")
    }

    @Test("SystemKeychainStore saves, reads, updates, and deletes tokens with WhenUnlocked accessibility")
    func systemStoreRoundTrip() throws {
        let backend = FakeSecBackend()
        let service = "com.lucasstopinski.devdeck.test"
        let store = SystemKeychainStore(service: service, operations: backend.operations)

        #expect(try store.read(for: .vercel) == nil)

        try store.save("sample-vercel-value", for: .vercel)
        #expect(try store.read(for: .vercel) == "sample-vercel-value")

        let storedEntry = backend.entry(service: service, account: .vercel)
        #expect(storedEntry?.accessible == (kSecAttrAccessibleWhenUnlocked as String))

        try store.save("  sample-vercel-value-v2\n", for: .vercel)
        #expect(try store.read(for: .vercel) == "sample-vercel-value-v2")
        let updatedEntry = backend.entry(service: service, account: .vercel)
        #expect(updatedEntry?.accessible == (kSecAttrAccessibleWhenUnlocked as String))

        try store.delete(for: .vercel)
        #expect(try store.read(for: .vercel) == nil)
    }

    @Test("SystemKeychainStore treats deleting a missing token as success")
    func systemStoreDeleteMissingIsIdempotent() throws {
        let backend = FakeSecBackend()
        let store = SystemKeychainStore(operations: backend.operations)

        try store.delete(for: .github)
    }

    @Test("SystemKeychainStore surfaces invalid UTF-8 data and unexpected Security errors")
    func systemStoreErrorHandling() throws {
        let backend = FakeSecBackend()
        let store = SystemKeychainStore(operations: backend.operations)

        backend.rawReadDataOverride = Data([0xFF, 0xFE, 0xFD])
        #expect(throws: KeychainStoreError.invalidTokenData) {
            _ = try store.read(for: .github)
        }
        backend.rawReadDataOverride = nil

        backend.forcedAddStatus = errSecAuthFailed
        #expect(throws: KeychainStoreError.unexpectedStatus(errSecAuthFailed)) {
            try store.save("sample-value", for: .github)
        }
        backend.forcedAddStatus = nil

        backend.forcedCopyStatus = errSecInteractionNotAllowed
        #expect(throws: KeychainStoreError.unexpectedStatus(errSecInteractionNotAllowed)) {
            _ = try store.read(for: .github)
        }
        backend.forcedCopyStatus = nil

        backend.forcedDeleteStatus = errSecAuthFailed
        #expect(throws: KeychainStoreError.unexpectedStatus(errSecAuthFailed)) {
            try store.delete(for: .github)
        }
        backend.forcedDeleteStatus = nil

        #expect(throws: KeychainStoreError.invalidTokenData) {
            try store.save("   \n ", for: .github)
        }

        try store.save("initial-value", for: .github)
        backend.forcedUpdateStatus = errSecInteractionNotAllowed
        #expect(throws: KeychainStoreError.unexpectedStatus(errSecInteractionNotAllowed)) {
            try store.save("next-value", for: .github)
        }
        backend.forcedUpdateStatus = nil
        #expect(try store.read(for: .github) == "initial-value")
    }
}

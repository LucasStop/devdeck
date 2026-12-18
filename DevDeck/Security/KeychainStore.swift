import Foundation
import Security

/// Chave de uma entrada do Keychain. Cada conta usa `<serviço>.<uuid>`; as chaves antigas (uma por serviço)
/// existem só para a migração de `AccountMigration`.
struct KeychainAccount: Hashable, Sendable {
    let rawValue: String

    static func token(for account: Account) -> KeychainAccount {
        KeychainAccount(rawValue: "\(account.service.rawValue).\(account.id.uuidString)")
    }

    static func sftp(_ serverId: UUID) -> KeychainAccount {
        KeychainAccount(rawValue: "server.\(serverId.uuidString).sftp")
    }

    static func ssh(_ serverId: UUID) -> KeychainAccount {
        KeychainAccount(rawValue: "server.\(serverId.uuidString).ssh")
    }

    static let legacyGitHub = KeychainAccount(rawValue: "github_token")
    static let legacyVercel = KeychainAccount(rawValue: "vercel_token")
}

enum KeychainStoreError: Error, Equatable, Sendable {
    case invalidTokenData
    case unexpectedStatus(OSStatus)
}

protocol KeychainStore: Sendable {
    func save(_ token: String, for account: KeychainAccount) throws
    func read(for account: KeychainAccount) throws -> String?
    func delete(for account: KeychainAccount) throws
}

struct KeychainSecOperations: Sendable {
    let add: @Sendable (CFDictionary) -> OSStatus
    let copyMatching: @Sendable (CFDictionary) -> (OSStatus, Data?)
    let update: @Sendable (CFDictionary, CFDictionary) -> OSStatus
    let delete: @Sendable (CFDictionary) -> OSStatus

    static let live = KeychainSecOperations(
        add: { query in
            SecItemAdd(query, nil)
        },
        copyMatching: { query in
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query, &result)
            return (status, result as? Data)
        },
        update: { query, attributes in
            SecItemUpdate(query, attributes)
        },
        delete: { query in
            SecItemDelete(query)
        }
    )
}

struct SystemKeychainStore: KeychainStore {
    static let defaultService = "com.lucasstopinski.devdeck.app"

    private let service: String
    private let operations: KeychainSecOperations

    init(
        service: String = SystemKeychainStore.defaultService,
        operations: KeychainSecOperations = .live
    ) {
        self.service = service
        self.operations = operations
    }

    func save(_ token: String, for account: KeychainAccount) throws {
        let normalized = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else {
            throw KeychainStoreError.invalidTokenData
        }
        let data = Data(normalized.utf8)
        var addQuery = baseQuery(for: account)
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked

        let addStatus = operations.add(addQuery as CFDictionary)
        if addStatus == errSecSuccess {
            return
        }

        guard addStatus == errSecDuplicateItem else {
            throw KeychainStoreError.unexpectedStatus(addStatus)
        }

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        let updateStatus = operations.update(
            baseQuery(for: account) as CFDictionary,
            attributesToUpdate as CFDictionary
        )
        guard updateStatus == errSecSuccess else {
            throw KeychainStoreError.unexpectedStatus(updateStatus)
        }
    }

    func read(for account: KeychainAccount) throws -> String? {
        var query = baseQuery(for: account)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        let (status, data) = operations.copyMatching(query as CFDictionary)
        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess else {
            throw KeychainStoreError.unexpectedStatus(status)
        }

        guard let data, let token = String(data: data, encoding: .utf8) else {
            throw KeychainStoreError.invalidTokenData
        }

        return token
    }

    func delete(for account: KeychainAccount) throws {
        let status = operations.delete(baseQuery(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainStoreError.unexpectedStatus(status)
        }
    }

    private func baseQuery(for account: KeychainAccount) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue
        ]
    }
}

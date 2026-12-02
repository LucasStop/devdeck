import Foundation

/// Escolhe o Keychain do app. Em SwiftUI Previews (Xcode define `XCODE_RUNNING_FOR_PREVIEWS`) usa o
/// Keychain em memória: o build Debug é ad-hoc, o cdhash muda a cada build e o Keychain real pediria
/// liberação de novo toda vez. Em Release sempre o Keychain do sistema.
enum AppKeychain {
    static func make(environment: [String: String] = ProcessInfo.processInfo.environment) -> any KeychainStore {
        #if DEBUG
        if environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" { return PreviewKeychainStore() }
        #endif
        return SystemKeychainStore()
    }
}

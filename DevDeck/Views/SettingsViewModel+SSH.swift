import Foundation

/// Rascunho dos campos de SSH do servidor selecionado (D12).
extension SettingsViewModel {
    var selectedServerChecksSSH: Bool {
        get { selectedServer?.ssh != nil }
        set { updateServer { $0.ssh = newValue ? ($0.ssh ?? SSHSettings()) : nil } }
    }

    var selectedSSHHost: String {
        get { selectedServer?.ssh?.endpoint.host ?? "" }
        set { updateServer { $0.ssh?.endpoint.host = newValue.trimmingCharacters(in: .whitespaces) } }
    }

    var selectedSSHPort: String {
        get { selectedServer?.ssh.map { $0.endpoint.port == 0 ? "" : String($0.endpoint.port) } ?? "" }
        set { updateServer { $0.ssh?.endpoint.port = Int(newValue) ?? 0 } }
    }

    var selectedSSHUser: String {
        get { selectedServer?.ssh?.endpoint.user ?? "" }
        set { updateServer { $0.ssh?.endpoint.user = newValue.trimmingCharacters(in: .whitespaces) } }
    }

    var selectedSSHPrefix: String {
        get { selectedServer?.ssh?.commandPrefix ?? "" }
        set { updateServer { $0.ssh?.commandPrefix = newValue.filter { !$0.isNewline } } }
    }

    var selectedSSHPattern: String {
        get { selectedServer?.ssh?.servicePattern ?? "" }
        set { updateServer { $0.ssh?.servicePattern = newValue.trimmingCharacters(in: .whitespaces) } }
    }

    var selectedSSHMetrics: Bool {
        get { selectedServer?.ssh?.readsMetrics ?? false }
        set { updateServer { $0.ssh?.readsMetrics = newValue } }
    }

    var selectedSSHSecret: String {
        get { selectedServer.flatMap { sshSecretDrafts[$0.id] } ?? "" }
        set {
            guard let id = selectedServer?.id else { return }
            sshSecretDrafts[id] = newValue
            connectionTests[id] = nil
        }
    }

    var selectedServerHasSSHSecret: Bool {
        guard let id = selectedServer?.id else { return false }
        return (try? keychain.read(for: .ssh(id))) != nil
    }
}

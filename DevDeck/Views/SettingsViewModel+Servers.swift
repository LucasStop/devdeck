import Foundation

/// Rascunho dos servidores (D12): só grava no `save()`.
extension SettingsViewModel {
    var selectedServer: Server? {
        servers.first { $0.id == selectedServerID } ?? servers.first
    }

    var selectedServerName: String {
        get { selectedServer?.name ?? "" }
        set { updateServer { $0.name = newValue } }
    }

    var selectedServerURL: String {
        get { selectedServer?.httpURL ?? "" }
        set { updateServer { $0.httpURL = newValue } }
    }

    func addServer() {
        let server = Server(id: UUID(), name: "Novo servidor", httpURL: "https://")
        servers.append(server)
        selectedServerID = server.id
    }

    func removeSelectedServer() {
        guard let id = selectedServer?.id else { return }
        servers.removeAll { $0.id == id }
        selectedServerID = servers.first?.id
    }

    /// A ordem do cadastro é a ordem do popover (quem está fora do ar continua subindo para o topo).
    func moveSelectedServer(by offset: Int) {
        guard let id = selectedServer?.id, let index = servers.firstIndex(where: { $0.id == id }),
              servers.indices.contains(index + offset) else { return }
        servers.swapAt(index, index + offset)
        selectedServerID = id
    }

    func updateServer(_ change: (inout Server) -> Void) {
        guard let id = selectedServer?.id, let index = servers.firstIndex(where: { $0.id == id }) else { return }
        change(&servers[index])
        connectionTests[id] = nil
    }

    var selectedServerChecksHTTP: Bool {
        get { selectedServer?.usesHTTP ?? false }
        set { updateServer { $0.checksHTTP = newValue } }
    }

    var selectedServerChecksSFTP: Bool {
        get { selectedServer?.sftp != nil }
        set { updateServer { $0.sftp = newValue ? ($0.sftp ?? .empty) : nil } }
    }

    var selectedSFTPHost: String {
        get { selectedServer?.sftp?.host ?? "" }
        set { updateServer { $0.sftp?.host = newValue.trimmingCharacters(in: .whitespaces) } }
    }

    var selectedSFTPPort: String {
        get { selectedServer?.sftp.map { $0.port == 0 ? "" : String($0.port) } ?? "" }
        set { updateServer { $0.sftp?.port = Int(newValue) ?? 0 } }
    }

    var selectedSFTPUser: String {
        get { selectedServer?.sftp?.user ?? "" }
        set { updateServer { $0.sftp?.user = newValue.trimmingCharacters(in: .whitespaces) } }
    }

    var selectedServerSecret: String {
        get { selectedServer.flatMap { serverSecretDrafts[$0.id] } ?? "" }
        set {
            guard let id = selectedServer?.id else { return }
            serverSecretDrafts[id] = newValue
            connectionTests[id] = nil
        }
    }

    var selectedServerHasSecret: Bool {
        guard let id = selectedServer?.id else { return false }
        return (try? keychain.read(for: .sftp(id))) != nil
    }

    /// Mensagem do primeiro servidor que não dá para checar. nil = todos válidos.
    var serverError: String? {
        servers.lazy.compactMap { self.error(in: $0) }.first
    }

    func error(in server: Server) -> String? {
        if !server.usesHTTP, server.sftp == nil, server.ssh == nil {
            return "Marque ao menos uma verificação em \(server.name)."
        }
        if server.usesHTTP, server.checkURL == nil {
            return "URL inválida em \(server.name): use http:// ou https://, sem usuário nem senha."
        }
        if server.sftp?.isComplete == false {
            return "Preencha host, porta e usuário do SFTP em \(server.name)."
        }
        if server.ssh?.endpoint.isComplete == false {
            return "Preencha host, porta e usuário do SSH em \(server.name)."
        }
        if server.ssh?.hasValidPattern == false {
            return "Serviços vigiados em \(server.name): use letras, números e @ . _ * -."
        }
        return nil
    }

    /// Grava as senhas digitadas e apaga as dos servidores removidos.
    func saveServerSecrets() throws {
        for (id, secret) in serverSecretDrafts where !secret.isEmpty && servers.contains(where: { $0.id == id }) {
            try keychain.save(secret, for: .sftp(id))
        }
        for (id, secret) in sshSecretDrafts where !secret.isEmpty && servers.contains(where: { $0.id == id }) {
            try keychain.save(secret, for: .ssh(id))
        }
        for removed in settings.servers where !servers.contains(where: { $0.id == removed.id }) {
            try keychain.delete(for: .sftp(removed.id))
            try keychain.delete(for: .ssh(removed.id))
        }
    }

    func commitServers() {
        for removed in settings.servers where !servers.contains(where: { $0.id == removed.id }) {
            settings.removeHostKeys(for: removed.id)
        }
        settings.servers = servers
        serverSecretDrafts = [:]
        sshSecretDrafts = [:]
    }
}

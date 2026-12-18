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

    func updateServer(_ change: (inout Server) -> Void) {
        guard let id = selectedServer?.id, let index = servers.firstIndex(where: { $0.id == id }) else { return }
        change(&servers[index])
    }

    /// Mensagem do primeiro servidor com URL que não serve para a checagem. nil = todos válidos.
    var serverError: String? {
        servers.first { $0.checkURL == nil }.map {
            "URL inválida em \($0.name): use http:// ou https://, sem usuário nem senha."
        }
    }
}

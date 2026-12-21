import SwiftUI

/// Aba Servidores (D12): lista, adicionar, remover e os campos do servidor selecionado.
extension SettingsView {
    var serversTab: some View {
        SettingsSplit {
            serversSidebar
        } detail: {
            serversDetail
        }
    }

    private var serversSidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Servidores")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(model.servers) { server in
                serverRow(server)
            }
            HStack(spacing: 8) {
                SettingsIconButton(symbol: "plus", help: "Adicionar servidor") { model.addServer() }
                SettingsIconButton(symbol: "arrow.up", help: "Subir") { model.moveSelectedServer(by: -1) }
                    .disabled(model.servers.first?.id == model.selectedServer?.id)
                SettingsIconButton(symbol: "arrow.down", help: "Descer") { model.moveSelectedServer(by: 1) }
                    .disabled(model.servers.last?.id == model.selectedServer?.id)
                SettingsIconButton(symbol: "minus", help: "Remover servidor") { model.removeSelectedServer() }
                    .disabled(model.selectedServer == nil)
            }
        }
    }

    private var serversDetail: some View {
        Form {
            if let server = model.selectedServer {
                Section {
                    serverField("Nome", text: Bindable(model).selectedServerName)
                    LabeledContent("Verificar") {
                        HStack(spacing: 12) {
                            Toggle("HTTP", isOn: Bindable(model).selectedServerChecksHTTP)
                            Toggle("SFTP", isOn: Bindable(model).selectedServerChecksSFTP)
                            Toggle("SSH", isOn: Bindable(model).selectedServerChecksSSH)
                        }
                        .toggleStyle(.checkbox)
                    }
                    if server.usesHTTP {
                        serverField("URL (HTTP)", text: Bindable(model).selectedServerURL)
                        helpText("HTTP: resposta 2xx ou 3xx conta como no ar.")
                    }
                    if server.sftp != nil {
                        sftpFields
                    }
                    if server.ssh != nil {
                        sshFields
                    }
                    ConnectionTestRow(state: model.selectedConnectionTest) {
                        Task { await model.testSelectedConnection() }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func serverRow(_ server: Server) -> some View {
        let isSelected = model.selectedServer?.id == server.id
        return Button {
            model.selectedServerID = server.id
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(server.name.isEmpty ? "Sem nome" : server.name)
                Text(checks(server))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.accentColor.opacity(0.15) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var sftpFields: some View {
        serverField("Host SFTP", text: Bindable(model).selectedSFTPHost)
        serverField("Porta", text: Bindable(model).selectedSFTPPort)
        serverField("Usuário", text: Bindable(model).selectedSFTPUser)
        LabeledContent("Senha ou chave privada") {
            SecureField(
                "",
                text: Bindable(model).selectedServerSecret,
                prompt: Text(model.selectedServerHasSecret ? "Salva no Keychain" : "Cole aqui")
            )
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .frame(width: 260)
            .accessibilityLabel("Senha ou chave privada")
        }
        helpText("Chave ed25519 sem passphrase ou senha; fica só no Keychain. A chave do servidor é fixada "
            + "no primeiro acesso.")
    }

    @ViewBuilder private var sshFields: some View {
        serverField("Host SSH", text: Bindable(model).selectedSSHHost)
        serverField("Porta SSH", text: Bindable(model).selectedSSHPort)
        serverField("Usuário SSH", text: Bindable(model).selectedSSHUser)
        LabeledContent("Chave privada SSH") {
            SecureField(
                "",
                text: Bindable(model).selectedSSHSecret,
                prompt: Text(model.selectedServerHasSSHSecret ? "Salva no Keychain" : "Cole aqui")
            )
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .frame(width: 260)
            .accessibilityLabel("Chave privada SSH")
        }
        serverField("Prefixo do comando", text: Bindable(model).selectedSSHPrefix)
        serverField("Serviços vigiados", text: Bindable(model).selectedSSHPattern)
        LabeledContent("Métricas") {
            Toggle("CPU, memória, disco, GPU", isOn: Bindable(model).selectedSSHMetrics)
                .toggleStyle(.checkbox)
        }
        helpText("Cada servidor liga só o que tem. Comandos só de leitura, sem sudo. Fora do ar ou serviço "
            + "vigiado parado deixa o ícone vermelho.")
    }

    private func checks(_ server: Server) -> String {
        let names = [server.usesHTTP ? "HTTP" : nil, server.sftp.map { _ in "SFTP" }, server.ssh.map { _ in "SSH" }]
        return names.compactMap { $0 }.joined(separator: " · ")
    }

    private func serverField(_ label: String, text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .frame(width: 260)
                .accessibilityLabel(label)
        }
    }
}

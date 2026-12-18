import SwiftUI

/// Aba Servidores (D12): lista, adicionar, remover e os campos do servidor selecionado.
extension SettingsView {
    var serversTab: some View {
        Form {
            Section {
                ForEach(model.servers) { server in
                    serverRow(server)
                }
                HStack {
                    Button("＋ Adicionar servidor") { model.addServer() }
                    Spacer()
                    Button("− Remover") { model.removeSelectedServer() }
                        .disabled(model.selectedServer == nil)
                }
                .buttonStyle(.link)
            } header: {
                Text("Servidores")
            }
            if let server = model.selectedServer {
                Section {
                    serverField("Nome", text: Bindable(model).selectedServerName)
                    serverField("URL (HTTP)", text: Bindable(model).selectedServerURL)
                    helpText("HTTP: resposta 2xx ou 3xx conta como no ar.")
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
                Text("HTTP")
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

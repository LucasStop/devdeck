import SwiftUI

/// Botão "Testar conexão" e o resultado ao lado (D12 v4, D15).
struct ConnectionTestRow: View {
    let state: ConnectionTest?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button("Testar conexão", action: action)
                .help("Experimenta o servidor em edição sem salvar")
                .disabled(state == .testing)
            switch state {
            case .testing:
                ProgressView()
                    .controlSize(.small)
                Text("Testando…")
                    .foregroundStyle(.secondary)
            case let .succeeded(message):
                Label(message, systemImage: "checkmark")
                    .foregroundStyle(.green)
            case let .failed(message):
                Label(message, systemImage: "xmark")
                    .foregroundStyle(.red)
            case nil:
                EmptyView()
            }
            Spacer(minLength: 0)
        }
        .font(.callout)
    }
}

#if DEBUG
#Preview("Sem teste") {
    ConnectionTestRow(state: nil) {}.padding()
}

#Preview("Testando") {
    ConnectionTestRow(state: .testing) {}.padding()
}

#Preview("Conectado") {
    ConnectionTestRow(state: .succeeded("SSH conectado em 149 ms · serviços encontrados: 2")) {}.padding()
}

#Preview("Falhou") {
    ConnectionTestRow(state: .failed("Chave recusada: confira usuário e chave")) {}.padding()
}
#endif

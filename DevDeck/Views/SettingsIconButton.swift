import SwiftUI

/// Botão só com ícone das listas de contas e servidores (D14, D15): o nome fica no tooltip e no rótulo de acessibilidade.
struct SettingsIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.bordered)
        .help(help)
        .accessibilityLabel(help)
    }
}

#if DEBUG
#Preview("Botões de ícone") {
    HStack {
        SettingsIconButton(symbol: "plus", help: "Adicionar") {}
        SettingsIconButton(symbol: "arrow.up", help: "Subir") {}
        SettingsIconButton(symbol: "minus", help: "Remover") {}
        SettingsIconButton(symbol: "arrow.down", help: "Descer") {}.disabled(true)
    }
    .padding()
}
#endif

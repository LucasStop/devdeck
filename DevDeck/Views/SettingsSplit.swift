import SwiftUI

/// Abas de serviço e de servidores em duas colunas (D14, D15): lista à esquerda, detalhe do item selecionado à direita.
struct SettingsSplit<Sidebar: View, Detail: View>: View {
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                sidebar
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 230)
            .background(.quaternary.opacity(0.4))
            Divider()
            detail
        }
    }
}

#if DEBUG
#Preview("Duas colunas") {
    SettingsSplit {
        Text("Lista")
    } detail: {
        Text("Detalhe")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .frame(width: 520, height: 160)
}
#endif

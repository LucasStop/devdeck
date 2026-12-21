import SwiftUI

/// Botão de ícone que abre o nome quando o mouse passa por cima (D14). `alwaysOpen` deixa o nome sempre visível.
struct ExpandingIconButton: View {
    let symbol: String
    let title: String
    var alwaysOpen = false
    var prominent = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .frame(width: 16, height: 16)
                if alwaysOpen || hovering {
                    Text(title)
                }
            }
        }
        .buttonStyle(.bordered)
        .tint(prominent ? .accentColor : nil)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityLabel(title)
    }
}

#if DEBUG
#Preview("Aberto e fechado") {
    HStack {
        ExpandingIconButton(symbol: "eye", title: "Revelar", alwaysOpen: true) {}
        ExpandingIconButton(symbol: "doc.on.doc", title: "Copiar") {}
        ExpandingIconButton(symbol: "checkmark.shield", title: "Testar", prominent: true) {}
    }
    .padding()
}
#endif

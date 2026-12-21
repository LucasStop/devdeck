import SwiftUI

/// Botão de ícone que abre o nome quando o mouse passa por cima e fecha ao sair (D14).
/// A largura do nome anima de 0 até a medida do texto.
struct ExpandingIconButton: View {
    let symbol: String
    let title: String
    var prominent = false
    let action: () -> Void
    @State private var hovering = false
    @State private var titleWidth: CGFloat = 0

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .frame(width: 16, height: 16)
                Text(title)
                    .fixedSize()
                    .opacity(hovering ? 1 : 0)
                    .frame(width: hovering ? titleWidth : 0, alignment: .leading)
                    .clipped()
                    .padding(.leading, hovering ? 6 : 0)
            }
        }
        .buttonStyle(.bordered)
        .tint(prominent ? .accentColor : nil)
        .background(alignment: .leading) { measure }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.2), value: hovering)
        .accessibilityLabel(title)
    }

    /// Mede o nome fora do layout, para a animação saber até onde abrir.
    private var measure: some View {
        Text(title)
            .fixedSize()
            .hidden()
            .background(GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size.width, initial: true) { _, width in titleWidth = width }
            })
    }
}

#if DEBUG
#Preview("Fechados (passe o mouse para abrir)") {
    HStack {
        ExpandingIconButton(symbol: "eye", title: "Revelar") {}
        ExpandingIconButton(symbol: "doc.on.doc", title: "Copiar") {}
        ExpandingIconButton(symbol: "checkmark.shield", title: "Testar", prominent: true) {}
    }
    .padding()
}
#endif

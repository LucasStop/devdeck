import AppKit
import SwiftUI

extension MenuBarStatus {
    /// Glifo distinto por estado: a cor nunca é o único sinal.
    var symbolName: String {
        switch self {
        case .ok: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .noData: "questionmark.circle"
        }
    }

    /// A label do MenuBarExtra é desenhada como template e perde a cor; verde e vermelho
    /// precisam de imagem não-template. Cinza fica template e acompanha a menu bar.
    var menuBarImage: NSImage {
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityLabel) ?? NSImage()
        let color: NSColor? = switch self {
        case .ok: .systemGreen
        case .failed: .systemRed
        case .noData: nil
        }
        guard let color,
              let image = base.withSymbolConfiguration(.init(paletteColors: [color])) else {
            base.isTemplate = true
            return base
        }
        image.isTemplate = false
        return image
    }

    var accessibilityLabel: String {
        switch self {
        case .ok: "DevDeck: tudo certo"
        case .failed: "DevDeck: falha em deploy"
        case .noData: "DevDeck: sem dados ou erro de consulta"
        }
    }
}

struct MenuBarStatusIcon: View {
    let status: MenuBarStatus

    var body: some View {
        Image(nsImage: status.menuBarImage)
            .accessibilityLabel(status.accessibilityLabel)
    }
}

#if DEBUG
#Preview("Ícone da menu bar — estados") {
    HStack(spacing: 16) {
        MenuBarStatusIcon(status: .ok)
        MenuBarStatusIcon(status: .failed)
        MenuBarStatusIcon(status: .noData)
    }
    .padding()
}
#endif

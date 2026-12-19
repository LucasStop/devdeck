import SwiftUI

/// Foto da conta nos Ajustes; sem foto (ou enquanto baixa), a inicial do nome.
struct AccountAvatar: View {
    let url: URL?
    let name: String

    var body: some View {
        AsyncImage(url: isPreview ? nil : url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Circle()
                .fill(.quaternary)
                .overlay(Text(name.prefix(1).uppercased()).font(.caption.weight(.semibold)))
        }
        .frame(width: 22, height: 22)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var isPreview: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }
}

#if DEBUG
#Preview("Avatar — sem foto") {
    AccountAvatar(url: nil, name: "acme")
        .padding()
}
#endif

import AppKit

/// Copia um segredo e o tira da área de transferência depois de um tempo, se ninguém copiou outra coisa.
enum Clipboard {
    static let secretLifetime: Duration = .seconds(60)

    @MainActor
    static func copySecret(
        _ text: String,
        to pasteboard: NSPasteboard = .general,
        clearAfter lifetime: Duration = secretLifetime
    ) async {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let marker = pasteboard.changeCount
        try? await Task.sleep(for: lifetime)
        if pasteboard.changeCount == marker {
            pasteboard.clearContents()
        }
    }
}

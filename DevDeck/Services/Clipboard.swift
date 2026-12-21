import AppKit

/// Copia um segredo e o tira da área de transferência depois de um tempo, se ninguém copiou outra coisa.
/// Os marcadores "concealed" e "transient" pedem aos gerenciadores de clipboard e ao Universal Clipboard
/// (iCloud, Handoff) que não guardem nem sincronizem o conteúdo.
enum Clipboard {
    static let secretLifetime: Duration = .seconds(60)
    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    @MainActor
    static func copySecret(
        _ text: String,
        to pasteboard: NSPasteboard = .general,
        clearAfter lifetime: Duration = secretLifetime
    ) async {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: concealedType)
        item.setData(Data(), forType: transientType)
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        let marker = pasteboard.changeCount
        // Cancelada antes do prazo também limpa: o segredo nunca fica no clipboard além do combinado.
        try? await Task.sleep(for: lifetime)
        if pasteboard.changeCount == marker {
            pasteboard.clearContents()
        }
    }
}

import AppKit

/// Abre URLs no navegador padrão. Atrás de protocolo para trocar por fake nos testes.
@MainActor
protocol URLOpening {
    func open(_ url: URL)
}

@MainActor
struct SystemURLOpener: URLOpening {
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

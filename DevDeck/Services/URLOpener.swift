import AppKit

/// Abre URLs no navegador padrão. Atrás de protocolo para trocar por fake nos testes.
@MainActor
protocol URLOpening {
    func open(_ url: URL)
    func copy(_ text: String)
    /// Abre o Terminal rodando o comando (só para "Abrir logs").
    func runInTerminal(_ command: String)
}

@MainActor
struct SystemURLOpener: URLOpening {
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Um arquivo `.command` abre no Terminal sem pedir permissão de automação. Só tem usuário, host e
    /// comando: a chave usada é a do próprio `ssh` do usuário.
    func runInTerminal(_ command: String) {
        let file = FileManager.default.temporaryDirectory.appending(path: "devdeck-logs.command")
        let script = "#!/bin/sh\n\(command)\n"
        guard (try? script.write(to: file, atomically: true, encoding: .utf8)) != nil,
              (try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)) != nil
        else { return }
        NSWorkspace.shared.open(file)
    }
}

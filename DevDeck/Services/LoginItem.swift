import ServiceManagement

/// Abertura no login atrás de protocolo: os testes usam fake e não registram o app de verdade.
@MainActor
protocol LoginItemControlling {
    func setEnabled(_ enabled: Bool) throws
}

@MainActor
struct SMAppServiceLoginItem: LoginItemControlling {
    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

import SwiftUI

/// Projetos com aviso de falha silenciado (D16). Aparece na aba Geral só quando há algum.
struct SettingsMutedProjects: View {
    @Bindable var model: SettingsViewModel

    var body: some View {
        if !model.mutedProjects.isEmpty {
            Section {
                ForEach(model.mutedProjects) { project in
                    LabeledContent(project.name) {
                        Button("Reativar") { model.reactivate(project) }
                            .help("Volta a avisar quando \(project.name) falhar")
                    }
                }
            } header: {
                Text("Projetos silenciados")
            } footer: {
                Text("Avisos de falha desses projetos ficam desligados até você reativar. "
                    + "O popover continua mostrando tudo.")
            }
        }
    }
}

#if DEBUG
#Preview("Projetos silenciados — com dois") {
    Form { SettingsMutedProjects(model: PreviewData.makeSettingsViewModel()) }
        .formStyle(.grouped)
        .frame(width: 520, height: 260)
}

#Preview("Projetos silenciados — nenhum (a seção some)") {
    Form {
        Section("Geral") { Text("Intervalo de atualização") }
        SettingsMutedProjects(model: PreviewData.makeSettingsViewModel(muted: []))
    }
    .formStyle(.grouped)
    .frame(width: 520, height: 200)
}
#endif

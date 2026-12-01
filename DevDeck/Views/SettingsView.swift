import AppKit
import SwiftUI

/// Tela de Ajustes (D04). Tokens nunca são exibidos depois de salvos: o campo volta vazio e mostra só "salvo".
struct SettingsView: View {
    @Bindable var model: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                Section("Tokens (ficam só no Keychain)") {
                    tokenRow("Vercel", account: .vercel, draft: $model.vercelDraft)
                    tokenRow("GitHub", account: .github, draft: $model.githubDraft)
                }
                Section("Projetos monitorados (carregados da Vercel)") {
                    projectRows
                }
                Section("Geral") {
                    LabeledContent("Intervalo de atualização") {
                        HStack(spacing: 6) {
                            Text("\(model.intervalSeconds) s")
                                .monospacedDigit()
                            Stepper(
                                "Intervalo de atualização",
                                value: $model.intervalSeconds,
                                in: SettingsViewModel.intervalRange,
                                step: SettingsViewModel.intervalStep
                            )
                            .labelsHidden()
                        }
                    }
                    Toggle("Abrir ao iniciar sessão", isOn: $model.launchAtLogin)
                    Toggle("Notificar quando um deploy falhar", isOn: $model.notifyOnFailure)
                }
            }
            .formStyle(.grouped)

            if let message = model.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancelar", action: closeWindow)
                    .keyboardShortcut(.cancelAction)
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .task { await model.reload() }
    }

    private func tokenRow(_ title: String, account: KeychainAccount, draft: Binding<String>) -> some View {
        let saved = model.savedTokens.contains(account)
        return LabeledContent(title) {
            HStack(spacing: 8) {
                SecureField(saved ? "••••••••" : "Cole o token", text: draft)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .accessibilityLabel("Token da \(title)")
                Text(saved ? "✓ salvo" : "não configurado")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var projectRows: some View {
        if model.isLoadingProjects {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Carregando projetos…")
                    .foregroundStyle(.secondary)
            }
        } else if let message = model.projectsMessage, model.projects.isEmpty {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            ForEach(model.projects) { project in
                Toggle(project.name, isOn: Binding(
                    get: { model.isMonitored(project.id) },
                    set: { _ in model.toggleProject(project.id) }
                ))
                .toggleStyle(.checkbox)
                .disabled(model.isMonitored(project.id) && model.checkedCount == 1)
            }
        }
    }

    private func save() {
        Task {
            await model.save()
            if model.errorMessage == nil { closeWindow() }
        }
    }

    private func closeWindow() {
        NSApp.keyWindow?.close()
    }
}

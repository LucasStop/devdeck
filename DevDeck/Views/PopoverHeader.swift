import SwiftUI

/// Abas do popover (Vercel, GitHub, Workflows) com contagem. O contador de Workflows só aparece
/// depois da primeira busca (`workflowCount == nil` antes disso).
struct PopoverTabPicker: View {
    @Binding var selection: PopoverTab
    let deploymentCount: Int
    let pullRequestCount: Int
    let workflowCount: Int?

    var body: some View {
        Picker("Fonte", selection: $selection) {
            Text("Vercel \(deploymentCount)").tag(PopoverTab.vercel)
            Text("GitHub \(pullRequestCount)").tag(PopoverTab.github)
            Text(workflowCount.map { "Workflows \($0)" } ?? "Workflows").tag(PopoverTab.workflows)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        // Ocupa a largura toda do popover, alinhada ao campo de busca; sem isso fica no tamanho do conteúdo.
        .frame(maxWidth: .infinity)
    }
}

/// Campo de busca da aba ativa, com lupa e texto de apoio por aba.
struct PopoverSearchField: View {
    @Binding var query: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("", text: $query, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }
}

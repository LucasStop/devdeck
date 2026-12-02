import SwiftUI

/// Abas do popover (Vercel, GitHub, Workflows) com contagem. O contador de Workflows só aparece
/// depois da primeira busca (`workflowCount == nil` antes disso). Barra própria, não o segmented
/// nativo: no macOS ele fica na largura do conteúdo, então aqui cada aba divide a largura igualmente.
struct PopoverTabPicker: View {
    @Binding var selection: PopoverTab
    let deploymentCount: Int
    let pullRequestCount: Int
    let workflowCount: Int?

    private struct Item: Identifiable {
        let tab: PopoverTab
        let label: String
        var id: PopoverTab { tab }
    }

    private var items: [Item] {
        [
            Item(tab: .vercel, label: "Vercel \(deploymentCount)"),
            Item(tab: .github, label: "GitHub \(pullRequestCount)"),
            Item(tab: .workflows, label: workflowCount.map { "Workflows \($0)" } ?? "Workflows")
        ]
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                tabButton(item)
            }
        }
        .padding(2)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fonte")
    }

    private func tabButton(_ item: Item) -> some View {
        let isSelected = selection == item.tab
        return Button {
            selection = item.tab
        } label: {
            Text(item.label)
                .font(.callout)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

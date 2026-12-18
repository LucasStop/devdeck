import SwiftUI

/// Abas do popover (Vercel, GitHub, Workflows, EAS, Servidores) com contagem. O contador de Workflows só aparece
/// depois da primeira busca (`workflowCount == nil` antes disso). Barra própria, não o segmented
/// nativo: no macOS ele fica na largura do conteúdo, então aqui cada aba divide a largura igualmente.
struct PopoverTabPicker: View {
    @Binding var selection: PopoverTab
    let deploymentCount: Int
    let pullRequestCount: Int
    let workflowCount: Int?
    let buildCount: Int
    let failingServerCount: Int

    private struct Item: Identifiable {
        let tab: PopoverTab
        let label: String
        var id: PopoverTab { tab }
    }

    private var items: [Item] {
        [
            Item(tab: .vercel, label: "Vercel \(deploymentCount)"),
            Item(tab: .github, label: "GitHub \(pullRequestCount)"),
            Item(tab: .workflows, label: workflowCount.map { "Workflows \($0)" } ?? "Workflows"),
            Item(tab: .eas, label: "EAS \(buildCount)"),
            Item(tab: .servers, label: "Servidores \(failingServerCount)")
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

#if DEBUG
private struct TabPickerPreview: View {
    @State var tab: PopoverTab
    let workflowCount: Int?

    var body: some View {
        PopoverTabPicker(
            selection: $tab,
            deploymentCount: 3,
            pullRequestCount: 3,
            workflowCount: workflowCount,
            buildCount: 2,
            failingServerCount: 1
        )
            .frame(width: 424).padding(8)
    }
}

#Preview("Abas — Vercel") { TabPickerPreview(tab: .vercel, workflowCount: nil) }
#Preview("Abas — GitHub") { TabPickerPreview(tab: .github, workflowCount: nil) }
#Preview("Abas — Servidores") { TabPickerPreview(tab: .servers, workflowCount: 3) }
#Preview("Abas — EAS") { TabPickerPreview(tab: .eas, workflowCount: 3) }
#Preview("Abas — Workflows com contador") { TabPickerPreview(tab: .workflows, workflowCount: 3) }
#Preview("Abas — Workflows antes da busca") { TabPickerPreview(tab: .workflows, workflowCount: nil) }

private struct SearchFieldPreview: View {
    @State var query: String
    let prompt: String

    var body: some View {
        PopoverSearchField(query: $query, prompt: prompt).frame(width: 424).padding(8)
    }
}

#Preview("Busca — vazia") { SearchFieldPreview(query: "", prompt: "Buscar workflow, repositório ou branch") }
#Preview("Busca — com texto") { SearchFieldPreview(query: "deploy", prompt: "Buscar projeto") }
#endif

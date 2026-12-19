import SwiftUI

/// Abas do popover (Vercel, GitHub, EAS, Servidores). O número é só o que pede atenção: vermelho com falha,
/// laranja sem. Workflows fica dentro de GitHub (chips). Barra própria: o segmented nativo não mostra
/// ícone com texto.
struct PopoverTabPicker: View {
    @Binding var selection: PopoverTab
    let badges: [PopoverTab: TabBadge]

    private struct Item: Identifiable {
        let tab: PopoverTab
        let label: String
        let icon: Image
        var id: PopoverTab { tab }
    }

    private var items: [Item] {
        [
            Item(tab: .vercel, label: "Vercel", icon: Image(.iconVercel)),
            Item(tab: .github, label: "GitHub", icon: Image(.iconGitHub)),
            Item(tab: .eas, label: "EAS", icon: Image(.iconExpo)),
            Item(tab: .servers, label: "Servidores", icon: Image(systemName: "server.rack"))
        ]
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                if item.tab != .vercel {
                    Spacer(minLength: 2)
                }
                tabButton(item)
            }
        }
        .padding(2)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fonte")
    }

    private func tabButton(_ item: Item) -> some View {
        let isSelected = selection == item.tab || (item.tab == .github && selection == .workflows)
        let badge = badges[item.tab]
        return Button {
            if !isSelected { selection = item.tab }
        } label: {
            HStack(spacing: 4) {
                item.icon
                    .resizable()
                    .scaledToFit()
                    .frame(width: 11, height: 11)
                    .accessibilityHidden(true)
                Text(item.label)
                    .font(.callout)
                    .lineLimit(1)
                if let badge {
                    Text("\(badge.count)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(badge.failed ? Color.red : Color.orange, in: Capsule())
                }
            }
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel(badge.map {
            "\(item.label), \($0.count) pedindo atenção\($0.failed ? ", com falha" : "")"
        } ?? item.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Botão de duas posições: chips "PRs"/"Workflows" e "Só alertas".
struct PopoverChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isOn ? Color.white : Color.primary)
        .background(
            isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
            in: RoundedRectangle(cornerRadius: 6)
        )
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Faixa de aviso: amarela quando passa sozinha, vermelha com "Corrigir conta" quando pede ação.
struct PopoverNoticeBanner: View {
    let notice: PopoverNotice
    let onFix: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(notice.text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if notice.isFixable {
                Button("Corrigir conta", action: onFix)
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
        .padding(.bottom, 4)
    }

    private var tint: Color { notice.isTransient ? .orange : .red }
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
    var badges: [PopoverTab: TabBadge] = [:]

    var body: some View {
        PopoverTabPicker(selection: $tab, badges: badges)
            .frame(width: 424).padding(8)
    }
}

#Preview("Abas — tudo certo") { TabPickerPreview(tab: .vercel) }
#Preview("Abas — com falha e em andamento") {
    var badges: [PopoverTab: TabBadge] = [:]
    badges[.vercel] = TabBadge([.running])
    badges[.github] = TabBadge([.failed, .queued])
    badges[.servers] = TabBadge([.failed])
    return TabPickerPreview(tab: .github, badges: badges)
}

#Preview("Chip — ligado e desligado") {
    HStack {
        PopoverChip(title: "PRs", isOn: true) {}
        PopoverChip(title: "Workflows · 2", isOn: false) {}
    }
    .padding()
}

#Preview("Aviso — token recusado") {
    PopoverNoticeBanner(notice: PopoverNotice(
        "A Vercel recusou o token da conta Pessoal.", error: APIError.unauthorized
    )) {}
        .frame(width: 424).padding(8)
}

#Preview("Aviso — limite de uso") {
    PopoverNoticeBanner(notice: PopoverNotice(
        "Limite de uso da Vercel atingido. O app tenta de novo sozinho.",
        error: APIError.rateLimited(retryAfter: 60)
    )) {}
        .frame(width: 424).padding(8)
}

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

#if DEBUG
import SwiftUI

/// Previews do popover (`MenuBarView`). Ficam neste arquivo para não editar `MenuBarView.swift`
/// e nunca entram no build Release.
private struct ExpandedMenuBarPreview: View {
    let store: StatusStore
    let lineToExpand: LineKey

    var body: some View {
        MenuBarView(store: store)
            .task {
                await store.refresh()
                if store.expansion.expanded != lineToExpand {
                    await store.toggleExpanded(lineToExpand)
                }
            }
    }
}

#Preview("Popover — Com dados") {
    MenuBarView(store: PreviewData.makePopulatedStore())
}

#Preview("Popover — Vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore())
}

#Preview("Popover — Sem tokens") {
    MenuBarView(store: PreviewData.makeUnconfiguredStore())
}

#Preview("Popover — Erro") {
    MenuBarView(store: PreviewData.makeErrorStore())
}

#Preview("Popover — Workflows") {
    MenuBarView(store: PreviewData.makePopulatedStore(), initialTab: .workflows)
}

#Preview("Popover — Workflows vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore(), initialTab: .workflows)
}

#Preview("Popover — Workflows erro parcial") {
    MenuBarView(store: PreviewData.makeWorkflowPartialErrorStore(), initialTab: .workflows)
}

#Preview("Popover — Linha expandida") {
    ExpandedMenuBarPreview(
        store: PreviewData.makePopulatedStore(),
        lineToExpand: .deployment(id: PreviewData.buildingDeploymentID)
    )
}
#endif

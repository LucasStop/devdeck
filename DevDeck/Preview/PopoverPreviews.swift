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

/// O canvas dimensiona a janela pelo primeiro layout (antes do refresh assíncrono) e não cresce depois,
/// cortando abas, busca e rodapé. Altura fixa evita isso.
private extension View {
    func previewFrame(height: CGFloat = 300) -> some View {
        frame(height: height, alignment: .top)
    }
}

#Preview("Popover — Com dados") {
    MenuBarView(store: PreviewData.makePopulatedStore())
        .previewFrame()
}

#Preview("Popover — Vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore())
        .previewFrame()
}

#Preview("Popover — Sem tokens") {
    MenuBarView(store: PreviewData.makeUnconfiguredStore())
        .previewFrame()
}

#Preview("Popover — Erro") {
    MenuBarView(store: PreviewData.makeErrorStore())
        .previewFrame()
}

#Preview("Popover — Workflows") {
    MenuBarView(store: PreviewData.makePopulatedStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Workflows vazio") {
    MenuBarView(store: PreviewData.makeEmptyStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Workflows erro parcial") {
    MenuBarView(store: PreviewData.makeWorkflowPartialErrorStore(), initialTab: .workflows)
        .previewFrame()
}

#Preview("Popover — Linha expandida") {
    ExpandedMenuBarPreview(
        store: PreviewData.makePopulatedStore(),
        lineToExpand: .deployment(id: PreviewData.buildingDeploymentID)
    )
    .previewFrame(height: 440)
}
#endif

import Foundation

/// "Reativar" dos projetos silenciados (D16): só marca no rascunho; `save()` grava.
/// O que for silenciado por uma notificação enquanto os Ajustes estão abertos não se perde,
/// porque o rascunho guarda só as reativações, não a lista inteira.
@MainActor
@Observable
final class MutedDraft {
    var reactivated: Set<String> = []

    func reset() {
        reactivated = []
    }
}

extension SettingsViewModel {
    var mutedProjects: [MutedProject] {
        settings.mutedProjects.filter { !mutedDraft.reactivated.contains($0.key) }
    }

    func reactivate(_ project: MutedProject) {
        mutedDraft.reactivated.insert(project.key)
    }

    func commitMuted() {
        settings.mutedProjects = mutedProjects
        mutedDraft.reset()
    }
}

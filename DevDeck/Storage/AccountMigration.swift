import Foundation

extension AccountService {
    /// Chave antiga do token deste serviço (versão de conta única).
    /// nil: o serviço não existia antes das contas, não há o que migrar.
    var legacyKeychainAccount: KeychainAccount? {
        switch self {
        case .github: .legacyGitHub
        case .vercel: .legacyVercel
        case .eas: nil
        }
    }
}

/// Primeira abertura com contas: o token e as seleções de antes viram a conta "Pessoal" de cada serviço.
/// Os UUIDs são fixos, então uma migração interrompida roda de novo sem duplicar conta.
/// Ordem: token novo, seleção, lista de contas, e só então apaga a chave antiga (sobra inofensiva se falhar).
@MainActor
struct AccountMigration {
    static let defaultLabel = "Pessoal"

    let settings: SettingsStore
    let keychain: any KeychainStore

    /// Lança se o Keychain falhar antes de gravar a lista: nada fica pela metade e a próxima abertura tenta de novo.
    func runIfNeeded() throws {
        guard !settings.hasStoredAccounts else { return }
        let legacy = settings.legacySelection
        var accounts: [Account] = []
        var legacyKeysToDelete: [KeychainAccount] = []

        for service in AccountService.allCases {
            guard let legacyKey = service.legacyKeychainAccount else { continue }
            let carried = Self.carriedSelection(for: service, from: legacy)
            let token = try keychain.read(for: legacyKey)
            guard token != nil || !carried.isEmpty else { continue }

            let account = Account(
                id: Self.fixedID(for: service),
                service: service,
                label: Self.defaultLabel,
                login: nil
            )
            if let token {
                try keychain.save(token, for: account.keychainAccount)
                legacyKeysToDelete.append(legacyKey)
            }
            settings.setSelection(carried, for: account.id)
            accounts.append(account)
        }

        settings.accounts = accounts
        settings.clearLegacySelection()
        for key in legacyKeysToDelete {
            try? keychain.delete(for: key)
        }
    }

    /// Cada serviço leva só a parte da seleção antiga que é dele.
    private static func carriedSelection(
        for service: AccountService,
        from legacy: AccountSelection?
    ) -> AccountSelection {
        guard let legacy else { return AccountSelection() }
        switch service {
        case .github:
            return AccountSelection(repositories: legacy.repositories, organizations: legacy.organizations)
        case .vercel:
            return AccountSelection(teamId: legacy.teamId, projectIds: legacy.projectIds)
        case .eas:
            return AccountSelection()
        }
    }

    private static func fixedID(for service: AccountService) -> UUID {
        switch service {
        case .github: UUID(uuidString: "6F1C2B0A-5E8D-4C3B-9A7F-1D2E3F4A5B6C") ?? UUID()
        case .vercel: UUID(uuidString: "7A2D3C1B-6F9E-4D4C-8B8A-2E3F4A5B6C7D") ?? UUID()
        case .eas: UUID()
        }
    }
}

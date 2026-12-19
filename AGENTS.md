# DevDeck

Contexto do projeto para a CLI de IA. Regras globais em `~/.claude/CLAUDE.md` valem; aqui só o específico do repo. `CLAUDE.md` e `GEMINI.md` são symlinks para este arquivo.

## O que é
App de menu bar no Mac que mostra, num olhar, o status dos deploys da Vercel, dos builds do EAS e a fila de PRs do GitHub.
Perfil: front · Stack: Swift (SwiftUI, XcodeGen) (ver `.projeto.yml`)

## Documentação (ler antes de mexer)
- [docs/PRD.md](docs/PRD.md): problema, histórias e critérios de aceite
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): partes do sistema e decisões (ADR em docs/adr/)
- [docs/TESTING.md](docs/TESTING.md): quais testes valem para cada parte e como rodar
- [DESIGN.md](DESIGN.md): design system
- [design/telas.md](design/telas.md): inventário de telas e aprovação

## Regras de fluxo
- Mudança de comportamento atualiza PRD/ARCHITECTURE/TESTING no mesmo PR.
- Teste no nível certo conforme `docs/TESTING.md`; bug corrigido ganha teste de regressão.
- Estratégia de testes e arquitetura precisam de "aprovado em AAAA-MM-DD" (Lucas) antes da implementação.
- Perfil front: tela só é implementada com protótipo `aprovada` em `design/telas.md`. Sem aprovação, parar e pedir.
- Componente ou token novo entra no `DESIGN.md` antes ou junto da tela, com todos os estados (padrão, foco, desabilitado, carregando, erro, vazio).
- A API é consumida por contrato: cliente tipado/validado nas bordas; nada de dado de API sem validar.

## Comandos
- Instalar: `brew install xcodegen swiftlint && xcodegen generate`
- Dev: `xcodegen generate && xcodebuild -scheme DevDeck -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO build`
- Build: `xcodebuild build -scheme DevDeck -configuration Release -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO (instalar e assinar: README)`
- Testes: `xcodebuild test -scheme DevDeck -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO` · E2E: N/A por enquanto (revisão manual de prints, ver docs/TESTING.md)
- Lint/typecheck: `swiftlint lint --strict`

## Convenções
- Swift 6 + SwiftUI (AppKit/UIKit onde preciso); projeto gerado por XcodeGen (`project.yml` é a fonte, `.xcodeproj` não se edita à mão); alvo macOS 14+.
- Lógica em ViewModels/serviços testáveis, sem dependência de SwiftUI; efeitos de sistema (arquivo, processo, rede) atrás de protocolo para trocar por fake nos testes.
- Estrutura: `DevDeck/` (código), `DevDeckTests/`, `project.yml`, `design/`.
- Depois de build/release, apagar `build.noindex/` e DerivedData; o app instalado fica só em `~/Applications/DevDeck.app`.
- Distribuição: uso pessoal, assinatura Apple Development local, sem notarização.
- Popover: a lista não mede altura (PreferenceKey e ViewThatFits falham no MenuBarExtra); sem scroll enquanto cabe na tela; acima disso ScrollView na altura da tela visível menos 200 pt (mínimo 360).
- Token e rede só atrás de protocolo (`KeychainStore`, `VercelClient`, `GitHubClient`, `EASClient`, `HTTPHealthChecking`); testes usam os fakes de `DevDeckTests`.
- SwiftUI Previews (`#Preview`) usam os fakes e dados descartáveis de `DevDeck/Preview/PreviewData.swift` (inteiro sob `#if DEBUG`, sem tocar Keychain real, defaults do app ou rede) para conferência visual rápida no Xcode, sem substituir a revisão manual de prints. Cada `#Preview` fica no arquivo da própria view, sob `#if DEBUG`, em dois níveis: compostos da tela (`MenuBarView.swift`, altura fixa) e isolados de cada componente, um por estado. `DevDeck/Preview/` guarda só fakes e dados de exemplo compartilhados (`PreviewData.swift`, `ComponentSamples.swift`). Barra de abas e campo de busca do popover são views próprias em `PopoverHeader.swift`. Em previews o `DevDeckApp` usa o Keychain em memória (`AppKeychain`, via `XCODE_RUNNING_FOR_PREVIEWS`): o build Debug é ad-hoc e o Keychain real pediria liberação a cada build.

## Notas do projeto
- Brief do projeto: [docs/brief.md](docs/brief.md).
- Decisões registradas: [docs/decisoes.md](docs/decisoes.md).
- Alvo: macOS 14+.
- Tokens do GitHub, da Vercel e da Expo ficam apenas no Keychain, nunca em arquivo ou log.

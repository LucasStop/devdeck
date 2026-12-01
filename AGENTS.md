# DevDeck

Contexto do projeto para a CLI de IA. Regras globais em `~/.claude/CLAUDE.md` valem; aqui só o específico do repo. `CLAUDE.md` e `GEMINI.md` são symlinks para este arquivo.

## O que é
App de menu bar no Mac que mostra, num olhar, o status dos deploys da Vercel e a fila de PRs do GitHub.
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
- Dev: `xcodebuild -scheme <PREENCHER: scheme> -destination 'platform=macOS' build` (painel na porta 3000, site na 3001)
- Build: `xcodebuild -scheme <PREENCHER: scheme> -configuration Release build`
- Testes: `xcodebuild test -scheme <PREENCHER: scheme> -destination 'platform=macOS'` · E2E: `xcodebuild test -scheme <PREENCHER: scheme de UI tests> -destination 'platform=macOS'`
- Lint/typecheck: `swiftlint --strict`

## Convenções
- Swift <PREENCHER: versão> + SwiftUI (AppKit/UIKit onde preciso); projeto gerado por XcodeGen (`project.yml` é a fonte, `.xcodeproj` não se edita à mão); alvo <PREENCHER: macOS 14+ | iOS 17+>.
- Lógica em ViewModels/serviços testáveis, sem dependência de SwiftUI; efeitos de sistema (arquivo, processo, rede) atrás de protocolo para trocar por fake nos testes.
- Estrutura: `<App>/` (código), `<App>Tests/`, `<App>UITests/`, `project.yml`, `design/`.
- Depois de build/release, apagar `build.noindex/` e DerivedData; o app instalado fica só em `~/Applications/<App>.app`.
- Distribuição: <PREENCHER: sem assinatura (uso pessoal) | notarização>.
- <PREENCHER: convenções específicas deste projeto>

## Notas do projeto
- Brief do projeto: [docs/brief.md](docs/brief.md).
- Decisões registradas: [docs/decisoes.md](docs/decisoes.md).
- Alvo: macOS 14+.
- Tokens do GitHub e da Vercel ficam apenas no Keychain, nunca em arquivo ou log.

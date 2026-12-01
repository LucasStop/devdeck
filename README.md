# DevDeck

App de menu bar no Mac que mostra, num olhar, o status dos deploys da Vercel e dos PRs do GitHub.

## Documentação
| Documento | Para quê |
|---|---|
| [docs/PRD.md](docs/PRD.md) | Problema, solução, histórias e critérios de aceite |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Partes do sistema, dados, segurança, deploy |
| [docs/TESTING.md](docs/TESTING.md) | Testes por parte, comandos e definição de pronto |
| [docs/adr/](docs/adr/) | Decisões de arquitetura |
| [DESIGN.md](DESIGN.md) | Design system (tokens, componentes, regras) |
| [design/telas.md](design/telas.md) | Telas, protótipos e status de aprovação |

Perfil: front · Stack: Swift (SwiftUI, XcodeGen)

## Requisitos
- <PREENCHER: versões de runtime, ferramentas>

## Começando
```bash
brew install xcodegen swiftlint && xcodegen generate
cp .env.example .env   # preencher valores; nunca commitar .env
xcodebuild -scheme <PREENCHER: scheme> -destination 'platform=macOS' build
```

## Testes
```bash
xcodebuild test -scheme <PREENCHER: scheme> -destination 'platform=macOS'
swiftlint --strict
```
Detalhes em [docs/TESTING.md](docs/TESTING.md).

## Contribuindo
- Trabalho começa numa issue; branch criada pela issue (`N-slug`).
- PR com `Closes #N`, título em Conventional Commits (`tipo(escopo): resumo`).
- UI: protótipo aprovado em `design/telas.md` antes de implementar.

## Licença
Licença MIT. Veja [LICENSE](LICENSE).

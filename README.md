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
- macOS 14+, Xcode com Swift 6, `xcodegen` e `swiftlint` (`brew install xcodegen swiftlint`).
- Certificado "Apple Development" no Keychain (para assinar o app instalado; sem ele o Keychain pede a senha a cada build).

## Instalar no Mac
```bash
xcodegen generate
xcodebuild build -scheme DevDeck -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build.noindex CODE_SIGNING_ALLOWED=NO -quiet
pkill -x DevDeck; rm -rf ~/Applications/DevDeck.app
cp -R build.noindex/Build/Products/Release/DevDeck.app ~/Applications/
ID=$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | awk '{print $2}')
codesign --force --deep --options runtime -s "$ID" ~/Applications/DevDeck.app
rm -rf build.noindex ~/Library/Developer/Xcode/DerivedData/DevDeck-*
open ~/Applications/DevDeck.app
```
O app fica só em `~/Applications/DevDeck.app`. Distribuição: uso pessoal, assinatura local, sem notarização.

## Contas e permissões
- **Vercel:** token de acesso (Account Settings > Tokens). Vale para o escopo pessoal e para times.
- **GitHub:** token *classic* com `repo` e `read:org` (token fine-grained só enxerga um dono e não lista organizações).
- Vários tokens por serviço (ex.: pessoal e empresa): Ajustes, aba do serviço, "Adicionar conta". Cada conta guarda a própria seleção.
- Tokens ficam só no Keychain (uma chave por conta), nunca em arquivo ou log.
- Notificações: o macOS pede permissão na primeira falha de deploy.
- Abrir no login: toggle em Ajustes, aba Geral.

## Testes
```bash
xcodegen generate && swiftlint lint --strict
xcodebuild test -scheme DevDeck -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
```
Detalhes em [docs/TESTING.md](docs/TESTING.md).

## Contribuindo
- Trabalho começa numa issue; branch criada pela issue (`N-slug`).
- PR com `Closes #N`, título em Conventional Commits (`tipo(escopo): resumo`).
- UI: protótipo aprovado em `design/telas.md` antes de implementar.

## Licença
Licença MIT. Veja [LICENSE](LICENSE).

# PRD — DevDeck

App de menu bar no Mac que mostra, num olhar, o status dos deploys da Vercel e dos PRs do GitHub.

## Problem Statement
Acompanhar o status dos deploys da Vercel e a fila de PRs do GitHub exige alternar entre ferramentas, sem aviso nativo imediato no Mac quando um build falha.

## Solution
App de menu bar em SwiftUI para macOS 14+ com ícone de estado (verde, vermelho ou cinza), deploys recentes da Vercel, fila de PRs do GitHub e notificação nativa em falhas de deploy, com tokens armazenados no Keychain.

## User Stories
Cada história tem critério de aceite, que vira teste (ver [TESTING.md](TESTING.md), seção Rastreabilidade).
Se a história envolve tela, ela aparece em [../design/telas.md](../design/telas.md).

| ID | História | Critério de aceite (dado / quando / então) |
|---|---|---|
| US-01 | Como <papel>, quero <ação>, para <benefício> | Dado <contexto>, quando <ação>, então <resultado> |

## Implementation Decisions
- Plataforma e stack: SwiftUI, Swift 6, macOS 14+, Keychain, UserNotifications
- Partes do sistema: ver [ARCHITECTURE.md](ARCHITECTURE.md).
- Decisões técnicas e de produto: ver [decisoes.md](decisoes.md).

## Design Decisions
- Design system: [../DESIGN.md](../DESIGN.md). Telas e aprovação: [../design/telas.md](../design/telas.md).
- <PREENCHER: decisões de experiência: plataforma, tema claro/escuro, idiomas>

## Testing Decisions
- Estratégia e matriz por parte: [TESTING.md](TESTING.md).
- <PREENCHER: o que torna um bom teste aqui, módulos que merecem teste mais pesado>

## Out of Scope
- EAS, health check de servidores, pendências, widgets, uso da cota (v2).

## Further Notes
- Marco: Semana 1 — DevDeck MVP rodando no Mac. Marco v2: Semana 4 — DevDeck v2 com EAS e health check. Pronto quando: usado por 1 semana seguida no trabalho real.

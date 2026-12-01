# DevDeck: brief

Objetivo: app de menu bar no Mac que mostra, num olhar, o status dos deploys e dos PRs.
Stack: SwiftUI, Swift 6, macOS 14+, Keychain, UserNotifications.

## Escopo do MVP
- Ícone na menu bar: verde (tudo certo), vermelho (falha), cinza (sem dados)
- Deploys recentes da Vercel por projeto: estado, branch e horário
- Fila de PRs do GitHub: abertos por mim e pedidos de review
- Notificação nativa quando um deploy falha
- Ajustes: tokens (Keychain), projetos monitorados, intervalo de atualização (padrão 60 s)

## Fora do escopo (v2)
EAS, health check de servidores, pendências, widgets, uso da cota.

## Definição de pronto
- Abre no login e fica abaixo de 1% de CPU parado
- Tokens só no Keychain, nunca em arquivo ou log
- Clientes de API com testes usando respostas gravadas
- README com instalação e permissões necessárias

## Terminais
- Opus: módulos (APIClient, StatusStore, MenuBarView) e issues
- Sonnet: views e store
- Haiku 1: clientes Vercel e GitHub, com testes
- Haiku 2: Keychain, ajustes e notificações
- AGY Flash: revisar prints da menu bar nos três estados

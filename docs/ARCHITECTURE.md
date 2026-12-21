# Arquitetura — DevDeck

Visão das partes do sistema e de como se conectam. Cada parte aqui ganha uma linha em [TESTING.md](TESTING.md). Decisões difíceis de reverter viram ADR em [adr/](adr/).
Parte com UI tem suas telas em [../design/telas.md](../design/telas.md).

Status: aprovada em 2026-12-01 (seção 7, Workflows / US-07: aprovada em 2026-12-02)

## 1. Contexto
- O que o sistema faz: app de menu bar nativo para macOS que mostra, num olhar, o status dos deploys recentes da Vercel e a fila de PRs do GitHub, com ícone de estado (verde, vermelho ou cinza) e notificação nativa quando um deploy falha (ver [PRD.md](PRD.md)).
- Quem usa e quem integra: usado pelo Lucas no Mac no dia a dia. Integra diretamente com as APIs REST da Vercel e do GitHub e com serviços nativos do macOS (Keychain, UserNotifications e Login Item).
- Restrições: prazo de 1 semana para o MVP rodando no Mac; custo zero (sem backend próprio); plataforma macOS 14+ com Swift 6 e SwiftUI; desempenho abaixo de 1% de CPU parado e abertura no login; tokens armazenados apenas no Keychain, nunca em arquivo ou log.

## 2. Partes do sistema

Inventário. Marcar `-` quando a parte não existe.

| Parte | Responsabilidade | Tecnologia | Dono / pasta | Depende de | Dado sensível? |
|---|---|---|---|---|---|
| Interface (web / mobile / nativo) | Ícone na menu bar (verde, vermelho, cinza), popover com deploys da Vercel e fila de PRs do GitHub (`MenuBarView`), e tela de ajustes (`SettingsView`) | SwiftUI (AppKit onde necessário), macOS 14+ | `DevDeck/Views/` | Domínio, Persistência, Autenticação | Não (nunca expõe token em log) |
| API / backend | `-` | `-` | `-` | `-` | `-` |
| Domínio / regras de negócio | Estado global (`StatusStore`), cálculo do estado do ícone, detecção de novos deploys com falha, filtro de projetos monitorados, linha expandida (`ExpandedLineStore`: qual linha está aberta, log do build e checks lidos sob demanda), parser do log (`BuildLogParser`), cálculo de etapas, durações e resumo de checks (`LineDetail`) e modelos tipados | Swift 6 (`@Observable`, sem dependência de SwiftUI) | `DevDeck/Store/`, `DevDeck/Models/`, `DevDeck/Services/`, `DevDeck/Views/LineDetail.swift` (lógica pura) | Integrações externas, Persistência, Jobs | Não |
| Persistência (banco, cache, arquivos) | Contas (`Account`: id, serviço, rótulo, login) e a seleção de cada uma (time e projetos da Vercel; repositórios e organizações do GitHub), preferências não sensíveis (intervalo de atualização padrão 60 s, abrir no login, notificação de falha) e último snapshot em memória. Migração de primeira abertura em `AccountMigration` | `UserDefaults` (atrás de protocolo) + `SMAppService` | `DevDeck/Storage/` | `-` | Não |
| Autenticação e permissões | Armazenamento, leitura e remoção de tokens pessoais da Vercel e do GitHub, uma chave por conta (`<serviço>.<uuid>`; as chaves antigas `github_token` e `vercel_token` só a migração lê); pedido de permissão de notificações | Keychain (`Security`) + `UserNotifications` (atrás de protocolos) | `DevDeck/Security/` | `-` | Sim (tokens GitHub e Vercel) |
| Integrações externas | Cliente HTTP base (`APIClient`) e clientes tipados `VercelClient` (login por `GET /v2/user`; lista de projetos da conta e deploys recentes: estado, branch, horário) e `GitHubClient` (login por `GET /user`) (busca `is:pr is:open author:@me` e `review-requested:@me`, sem filtro por repo; `GET /user/orgs` para listar organizações; `is:pr is:open org:<login>` por organização marcada; `GET /repos/{owner}/{repo}/pulls/{n}` para o `head.sha` de uma linha expandida; `GET /repos/{owner}/{repo}/commits/{sha}/check-runs` para os checks dela) e leitura do log do build pelo `VercelClient` (`GET /v3/deployments/{id}/events` com `builds=1`, `limit=200` e `teamId` quando houver) | `URLSession` + `Codable` (validação nas bordas) | `DevDeck/Networking/` | Autenticação | Sim (header `Authorization` em HTTPS) |
| Jobs, filas, agendamentos | Polling periódico configurável (padrão 60 s) e disparo de notificação nativa em falha de deploy | Swift Concurrency (`Task` / `ContinuousClock`) + `UserNotifications` | `DevDeck/Services/` | Domínio, Integrações externas | Não |
| CLI / automações | `-` | `-` | `-` | `-` | `-` |
| Dados / ETL / ML | `-` | `-` | `-` | `-` | `-` |
| Infra, deploy e observabilidade | Geração de projeto, lint, CI em macOS, empacotamento em `~/Applications/DevDeck.app` e logs locais sem segredos | XcodeGen (`project.yml`), SwiftLint, GitHub Actions, `OSLog` | `project.yml`, `.github/workflows/` | `-` | Não (tokens nunca logados) |

## 3. Diagrama

```mermaid
flowchart LR
  U[Usuário] --> UI[MenuBarView e SettingsView]
  UI --> S[StatusStore]
  UI --> SET[SettingsStore / UserDefaults]
  UI --> KC[KeychainStore / Keychain]
  POLL[PollingScheduler] --> S
  S --> SET
  S --> NOTIF[NotificationService / UserNotifications]
  S --> VC[VercelClient]
  S --> GH[GitHubClient]
  VC --> HTTP[APIClient]
  GH --> HTTP
  HTTP --> KC
  HTTP --> VAPI[Vercel API]
  HTTP --> GAPI[GitHub API]
```

## 4. Fluxos principais
- **Configuração inicial (`US-05`)**: o usuário abre `SettingsView`, informa os tokens da Vercel e do GitHub, escolhe o time da Vercel (ou conta pessoal), marca os projetos monitorados na lista carregada pela API da Vercel, os repositórios monitorados na lista carregada do GitHub (`GET /user/repos`) e as organizações monitoradas (`GET /user/orgs`, todas desmarcadas por padrão), define o intervalo de atualização (padrão 60 s) e a opção de abrir no login. Os tokens vão para o `KeychainStore`; as preferências vão para o `SettingsStore` (`UserDefaults` e `SMAppService`). O `StatusStore` dispara uma atualização imediata.
- **Polling e ícone na menu bar (`US-01`)**: o `PollingScheduler` acorda no intervalo configurado e aciona o `StatusStore`, que chama `VercelClient` e `GitHubClient` em paralelo via `APIClient`. O `StatusStore` calcula o estado global — verde (tudo certo), vermelho (algum deploy monitorado falhou) ou cinza (sem tokens, sem dados ou erro de consulta) — e atualiza o ícone na menu bar.
- **Consulta de deploys e PRs (`US-02`, `US-03`)**: ao clicar no ícone da menu bar, o `MenuBarView` lê o snapshot atual do `StatusStore` e mostra duas abas (Vercel e GitHub) com contagem, busca da aba ativa e lista rolável de altura fixa com rodapé fixo. A aba Vercel lista deploys recentes dos projetos marcados (projeto, estado, branch e horário); a aba GitHub lista a fila de PRs (`is:pr is:open author:@me` e `review-requested:@me`) filtrada pelos repositórios marcados, somada aos PRs abertos das organizações marcadas, sem duplicar por id. Fonte sem nada marcado não busca nada e não conta para o ícone. Clicar em um deploy ou PR abre a URL correspondente no navegador padrão.
- **Linha expandida (`US-06`)**: tocar numa linha do popover chama `StatusStore.toggleExpanded`, que deixa só aquela linha aberta (tocar de novo, ou abrir outra linha em qualquer aba, recolhe a anterior). Na Vercel, o `ExpandedLineStore` lê o log do build só para deploy em fila, em build ou com erro (uma vez, no caso de erro); falha ou marcador desconhecido no log cai nas etapas base, sem erro na linha. No GitHub, busca o `head.sha` do PR uma vez e recarrega os check runs a cada ciclo. As leituras da linha aberta acontecem dentro do ciclo do `StatusStore.refresh()`, sem timer próprio, e linhas recolhidas não geram chamada extra. Se o deploy ou PR aberto sai do snapshot, a linha é recolhida, para não contar na altura da lista. A média de duração vem dos deploys prontos já carregados, sem chamada extra. Token vem do Keychain e nunca entra em log ou URL além do path do recurso.
- **Notificação de deploy com falha (`US-04`)**: ao atualizar os deploys, o `StatusStore` compara com o conjunto de deploys já notificados. Se detectar um deploy novo em estado de falha, chama o `NotificationService` (`UserNotifications`) com projeto, branch e, quando a API informa, autor e mensagem do commit (`CommitInfo`, lido do `meta` do deploy da Vercel e de `gitCommitMessage`, `gitCommitHash` e `initiatingActor` do build da Expo), evitando alertas duplicados. Projetos em `SettingsStore.mutedProjects` não notificam. A notificação leva uma categoria com as ações "Abrir logs" ou "Abrir build" e "Silenciar projeto"; o `NotificationResponder` (delegate do `UNUserNotificationCenter`, instalado só fora de testes e previews) abre a URL ou grava o silenciamento.
- **v2, EAS e servidores (`US-08`, `US-09`) — aprovado em 2026-12-18 (Lucas)**: `EASClient` (API GraphQL da Expo, token no Keychain) lista os builds dos projetos marcados (um token só); `ServerHealthChecker` faz o HTTP com `URLSession` e o SFTP (conectar, autenticar, listar) atrás de um protocolo. Os dois entram no ciclo do `StatusStore.refresh()` e no cálculo do ícone. Senha ou chave privada só no Keychain, chave do host verificada no primeiro uso e fixada. Implementação do SFTP e do SSH: Citadel 0.11.1 (MIT; ver decisoes.md), com chave ed25519 sem passphrase ou senha; cada comando é um `exec` (entrada padrão exige macOS 15). Serviços com falha saem de `systemctl list-units --failed`, e as métricas lidas há menos de 30 s são reaproveitadas. Métricas (opcionais por servidor): comandos só de leitura, sem sudo (`/proc/loadavg`, `/proc/meminfo`, `/proc/uptime`, `nproc`, `df -P /`), em Linux, com usuário e chave SSH dedicados, criados para o DevDeck (chave com shell expõe mais que SFTP). As métricas só são lidas com a linha expandida, como na `US-06`. Autenticação recusada (SFTP ou SSH) suspende as tentativas naquele servidor por 15 min ou até os ajustes dele mudarem, para não acionar bloqueio de IP (fail2ban). Histórico de 24 h em arquivo local em Application Support, sem segredos; com o app fechado há lacuna. Gráficos com Swift Charts (nativo). HTTP, SFTP e SSH são opcionais por servidor. Servidor só SSH: prefixo de comando configurável (ex.: `wsl.exe -d <distro>` em Windows com WSL), serviços vigiados por padrão de nome do systemd (`systemctl list-units`) e GPU por `nvidia-smi` quando existir; o estado dos serviços é lido em todo ciclo (afeta o ícone), as métricas só com a linha expandida.

## 5. Dados
- Entidades principais e relações:
  - `Deployment`: `id`, `projectId`, `projectName`, `state`, `branch`, `createdAt`, `url`.
  - `PullRequest`: `id`, `number`, `title`, `repository`, `author`, `role` (`authored` | `reviewRequested` | `organization`), `updatedAt`, `url`.
  - `Deployment` também carrega `buildingAt` e `readyAt` (opcionais, da API da Vercel), usados nas etapas e na média.
  - `BuildLogEvent`: `createdAt`, `text` (um evento do log do build). `BuildStage`: etapa fina (`clone`, `build`, `deploy`, `checks`) com o instante em que começou, extraída do log por `BuildLogParser`.
  - `CheckRun`: `id`, `name`, `status` (`queued` | `in_progress` | `completed`), `conclusion`, `startedAt`, `completedAt`. Vive só na linha expandida.
  - `MenuBarStatus`: `ok` (verde) | `failed` (vermelho) | `noData` (cinza).
  - `Account`: `id` (UUID), `service` (`github` | `vercel`), `label` (rótulo livre, padrão "Pessoal"), `login` (opcional; vem da validação do token). Token no Keychain com chave `<serviço>.<uuid>`.
  - `AccountSelection` (por conta): `teamId` (Vercel; nil = conta pessoal), `projectIds` (Vercel), `repositories` (`owner/repo`) e `organizations` (login) (GitHub). Conta sem seleção gravada = nada marcado.
  - `Deployment` e `PullRequest` carregam `accountId`, a conta que os trouxe; a linha expandida usa o token dessa conta.
  - `AppSettings` (global): `refreshIntervalSeconds` (padrão `60`), `notifyOnFailure`, `launchAtLogin`.
- Migração (primeira abertura com contas): o token antigo e as seleções antigas viram a conta "Pessoal" de cada serviço, com UUIDs fixos, então uma migração interrompida roda de novo sem duplicar. Ordem: token novo no Keychain, seleção, lista de contas, e só então apaga as chaves antigas.
- Retenção, backup e migração: sem banco de dados persistente no MVP. O snapshot de deploys e PRs vive apenas em memória e é renovado a cada polling. Preferências simples ficam em `UserDefaults` e tokens ficam no Keychain do macOS; não há migração de schema nem backup próprio.

## 6. Segurança e privacidade
- Autenticação / autorização: tokens pessoais (PAT) da Vercel e do GitHub com escopo mínimo de leitura, configurados pelo usuário nos Ajustes.
- Segredos: tokens armazenados exclusivamente no Keychain do macOS (`kSecAttrAccessibleWhenUnlocked`), nunca em `UserDefaults`, arquivo, repositório ou log. Não há `.env` em runtime (variáveis de ambiente não são usadas pelo app).
- Dados pessoais e LGPD: app nativo de uso pessoal local no Mac, sem servidor intermediário, sem telemetria e sem coleta de dados de terceiros.

## 7. Ambientes e deploy
- Ambientes: local (Mac do Lucas com Xcode/XcodeGen) e CI (GitHub Actions em runner macOS para build, lint e testes).
- Portas locais: N/A (app nativo macOS, sem servidor HTTP local).
- Deploy: build Release local com `xcodebuild -scheme DevDeck -configuration Release build`, instalação em `~/Applications/DevDeck.app` e remoção de `build.noindex/` e DerivedData. Rollback: reinstalar o `.app` anterior ou recompilar o commit anterior.
- Distribuição: assinatura "Sign to Run Locally" com o time pessoal do Lucas, para o Keychain não pedir permissão a cada build.

## 8. Qualidade e operação
- Estratégia de testes: [TESTING.md](TESTING.md).
- Observabilidade (logs, métricas, alertas): logs locais estruturados via `OSLog` (sem gravar tokens ou headers `Authorization`); falhas de rede ou autenticação exibidas diretamente no popover com ação clara.
- Requisitos não funcionais com meta:
  - Desempenho: `< 1%` de CPU parado (definição de pronto em [brief.md](brief.md)).
  - Inicialização: abre no login via `SMAppService`.
  - Acessibilidade: rótulos de acessibilidade no ícone da menu bar e nos itens do popover; cor nunca é o único sinal de estado.
  - Compatibilidade: macOS 14+ (Sonoma e superiores).

- **Popover v3 (`US-10`) — aprovado em 2026-12-18 (Lucas)**: o CI dos PRs vem de uma chamada GraphQL por conta (`nodes(ids:)`, 100 por vez), depois da busca; falha nela deixa a linha sem estado. Workflows passa a ser buscado com a aba GitHub aberta (chips PRs e Workflows), com ETag e janela de 120 s. Servidor fixado lê métricas a cada ciclo do popover aberto (no máximo a cada 30 s), um SSH por vez; o agendador em segundo plano não lê. "Abrir logs" grava um `.command` temporário só com usuário, host e `journalctl` (caracteres validados) e usa o `ssh` e as chaves do usuário, não a chave do Keychain.

## 9. Riscos e dívida conhecida
- Marcadores das etapas finas são texto do log da Vercel, sem contrato público estável: marcador novo ou mudança de texto cai no fallback (etapas base) e precisa de ajuste em `BuildLogParser`. Validar com um deploy real antes de depender deles.
- Campo `created` de `GET /v3/deployments/{id}/events` assumido em milissegundos (igual ao `created` de `/v6/deployments`); se a API devolver outra unidade, as durações da linha expandida ficam erradas.
- Rate limit das APIs da Vercel ou do GitHub com polling a cada 60 s: impacto de dados desatualizados ou ícone cinza; mitigação com intervalo configurável, tratamento explícito de HTTP 429 e backoff temporário. O `APIClient` lê o corpo do 403: texto de "rate limit" vira `rateLimited` (60 s por padrão) e SSO ou política da organização vira `accessDenied`, que o popover mostra como "sem acesso" em vez de "tente de novo". O limite secundário do GitHub não é consultável e chamar durante o bloqueio o estende: depois de um `rateLimited` a busca de PRs para por `Retry-After` ou, sem ele, 1, 2, 4... até 10 min (`GitHubBackoff`), valendo também para Recarregar e agendador, que seguem atualizando os deploys. As duas buscas de PR de um token rodam em sequência. Com o popover aberto o refresh roda a cada 15 s só para deploys: os PRs são buscados no máximo a cada 120 s (`refresh(reusingPullRequestsWithin:)`). Cada fonte de PRs (repositórios e cada organização) falha sozinha: a conta continua carregada com um aviso por fonte (`AccountOutcome.partialErrors`) e só falha se nenhuma fonte carregou.
- Notificações repetidas para o mesmo deploy falho entre ciclos de polling: impacto de ruído para o usuário; mitigação mantendo em memória o conjunto de `Deployment.id` já notificados.
- Prompts repetidos do Keychain entre builds: mitigado usando assinatura "Sign to Run Locally" com o time pessoal do Lucas.
- Viabilidade do uso de cota (Claude Code e AGY): risco de não existir fonte local confiável; mitigação isolando o tema num spike de 1 dia fora do caminho crítico do MVP (sai do escopo se inviável).

## 10. Decisões (ADR)

| ADR | Decisão | Status |
|---|---|---|
| [0001](adr/0001-exemplo.md) | Tokens do GitHub e da Vercel exclusivamente no Keychain, nunca em arquivo ou log (registrado em [decisoes.md](decisoes.md)) | aceita (pendente formalizar ADR) |
| — | Uso da cota (Claude Code e AGY) como spike de 1 dia fora do caminho crítico do MVP (registrado em [decisoes.md](decisoes.md)) | aceita (ver [decisoes.md](decisoes.md)) |
| — | Várias contas por serviço: conta com UUID e token em chave própria no Keychain, seleção por conta, busca em paralelo com dedup por id (deploy) e URL (PR) e erro isolado por conta (registrado em [decisoes.md](decisoes.md)) | aceita |
| — | App nativo sem backend próprio, com efeitos de sistema (rede, Keychain, UserDefaults, notificações) atrás de protocolos para fakes nos testes | proposta |

## 7. Aba Workflows (US-07, aprovada em 2026-12-02)
- **Fonte:** `GET /repos/{owner}/{repo}/actions/runs?per_page=20` por repositório marcado de cada conta do GitHub (a mesma seleção dos PRs). Sem filtro de status na chamada; o app mantém só `queued`, `waiting`, `pending` e `in_progress`. Organizações marcadas não entram: não há endpoint de execuções por organização, e listar os repositórios de cada uma multiplicaria as chamadas.
- **Cliente e modelo:** `GitHubClient.fetchWorkflowRuns(repository:token:etag:)` e `WorkflowRun` (id, workflow, repositório, branch, evento, status, início, URL, conta). A chamada usa `If-None-Match`: 304 reaproveita a lista anterior e não conta no limite primário.
- **Domínio:** `StatusStore.workflowRuns` e `workflowAccounts`, com falha por repositório isolada em `partialErrors` (mesmo desenho dos PRs). Sem efeito no estado do ícone.
- **Carga (o ponto de risco):** com 89 repositórios marcados são 89 chamadas por ciclo. Mitigação: só busca com a aba Workflows aberta (zero custo fora dela), no máximo a cada 120 s, no máximo 4 repositórios em paralelo, ETag, e o mesmo `GitHubBackoff` dos PRs (um limite de taxa pausa as duas buscas). Estimativa: 89 chamadas a cada 120 s, a maioria 304, bem abaixo dos 5.000 por hora e dos 900 pontos por minuto do limite secundário.
- **Interface:** terceira aba "Workflows" no popover (D08), ao lado de Vercel e GitHub, com contador de execuções em andamento.

## Foto da conta (2026-12-19)

`Account.avatarURL`: GitHub e Vercel têm URL pública pelo login; a Expo entrega `profilePhoto` por GraphQL, guardada em `Account.photoURL`. Sem foto, a tela mostra a inicial do nome.

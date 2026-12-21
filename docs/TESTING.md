# Estratégia de testes — DevDeck

Decisão de quais testes valem para cada parte do projeto. Catálogo de tipos e matriz default: `~/.claude/TESTES.md`. Partes definidas em [ARCHITECTURE.md](ARCHITECTURE.md). Estratégia aprovada pelo Lucas antes da implementação.

Status: aprovada em 2026-12-01 (linha US-07 da seção 5: aprovada em 2026-12-02)

## 1. Formato da suíte
- Formato: Troféu
- Por quê: O risco mora na interação entre estado (`StatusStore`), clientes de API (`VercelClient`, `GitHubClient`), Keychain e UI da menu bar, não em funções isoladas: análise estática na base, testes unitários/integração com fakes e respostas gravadas como foco, e poucas jornadas de UI/manuais críticas.

## 2. Testes por parte

Preencher uma linha por parte listada em ARCHITECTURE.md. Tipos: estático, unitário, componente, integração, API, contrato, E2E, aceitação, visual, desempenho, segurança, acessibilidade, migração.

| Parte | Risco principal | Tipos aplicados | Ferramenta | Roda em | Fora de escopo e motivo |
|---|---|---|---|---|---|
| Interface (`MenuBarView`, `SettingsView` e ícone na menu bar) | Estado visual errado nos 3 estados (verde, vermelho, cinza), divergência do protótipo aprovado, regressão de acessibilidade | estático, componente, visual, acessibilidade, E2E | SwiftLint; SwiftUI Previews; XCUITest (`performAccessibilityAudit`) + Accessibility Inspector; revisão manual de prints | local, PR (E2E/a11y); antes de release (revisão de prints) | E2E só nas jornadas críticas (abrir popover, abrir ajustes); sem `swift-snapshot-testing` no MVP (prints revisados manualmente) |
| Domínio / regras de negócio (`StatusStore` e modelos) | Cálculo errado do estado global, notificação duplicada ou perdida em falha de deploy, filtro errado de projetos | unitário, integração | Swift Testing / XCTest com fakes de rede, storage e notificação | local, PR | |
| Persistência (`SettingsStore` / `UserDefaults` e Login Item) | Intervalo inválido, perda de projetos monitorados, falha ao registrar abertura no login | unitário, manual no Mac | Swift Testing / XCTest (`UserDefaults` em suite isolada); teste manual de login no Mac | local, PR (unitário); antes de release (manual) | `SMAppService` não roda de forma confiável no CI headless |
| Autenticação e permissões (`KeychainStore` e `UserNotifications`) | Vazamento de token em arquivo/log, erro ao salvar/ler/remover no Keychain, chave de conta colidindo entre contas, migração que perde token em falha de leitura, permissão de notificação negada mal tratada | unitário, integração, segurança, migração, manual no Mac | Swift Testing / XCTest com fake de protocolo; gitleaks; revisão de entitlements e logs; teste manual no Mac | local, PR (unitário + gitleaks); antes de release (manual) | Keychain real e banner de notificação nativa no CI headless |
| Integrações externas (`APIClient`, `VercelClient`, `GitHubClient`) | Contrato divergente das APIs da Vercel/GitHub, erro HTTP (401, 403, 429, 5xx) ou JSON inesperado mal tratado; 403 sem distinguir limite de taxa de permissão (SSO ou política da org) pelo corpo da resposta; falha de uma org apagando os PRs que carregaram; refresh rápido ou Recarregar estourando o limite de busca do GitHub (backoff exponencial, buscas em sequência) | contrato, integração com respostas gravadas | Swift Testing / XCTest com `URLProtocol` stub e fixtures JSON gravadas em `DevDeckTests/Fixtures/` | local, PR | API real da Vercel ou GitHub nunca roda no PR (evita flakiness e exposição de token) |
| Jobs e agendamentos (`PollingScheduler` e `NotificationService`) | Consumo > 1% de CPU parado, tasks duplicadas ao mudar intervalo, notificação repetida | unitário, desempenho | Swift Testing / XCTest com relógio/scheduler injetável; XCTest `measure` + Instruments / Activity Monitor | local, PR (unitário); antes de release (desempenho) | |
| Infra, build e empacotamento (XcodeGen, CI, bundle `.app`) | `project.yml` dessincronizado, warning ignorado, segredo commitado | estático, smoke | `xcodegen generate`, `swiftlint --strict`, `gitleaks`, `xcodebuild` | local (lefthook), PR (CI) | |

"Roda em": local (pré-commit ou sob demanda), PR (CI bloqueante), deploy (smoke pós-deploy), nightly (agendado).

## 3. Testes do projeto inteiro
- Estático: `swiftlint --strict` + compilador Swift 6 com warnings como erro + `gitleaks`, no `lefthook.yml` e no CI.
- Smoke: primeiro job do CI gera o projeto com `xcodegen generate`, compila o scheme `DevDeck` em macOS e executa a suíte de testes; após build Release local em `~/Applications/DevDeck.app`, smoke manual abrindo o app e verificando o ícone na menu bar.
- Regressão: a suíte completa roda em todo PR. Bug corrigido entra com teste que falha antes da correção, no mesmo PR.
- Aceitação: cada história do `PRD.md` tem ao menos um teste (ou checagem manual descrita) ligado ao critério de aceite. Mapa em [Rastreabilidade](#5-rastreabilidade).
- Exploratório: antes de fechar o MVP (Semana 1) e antes de cada release, charter de 30 min no Mac do Lucas cobrindo abertura no login, tokens válidos/inválidos, perda de rede (ícone cinza), deploy com falha (ícone vermelho + notificação nativa) e CPU parado.
- Não funcionais: desempenho (XCTest `measure` + Instruments / Activity Monitor; meta `< 1%` de CPU parado), segurança (`gitleaks` + revisão de entitlements, Keychain e ausência de tokens em logs/arquivos), acessibilidade (`XCUITest` `performAccessibilityAudit` + Accessibility Inspector), compatibilidade (macOS 14+; não há alvo iOS neste repo — projetos iOS exigem teste em aparelho físico antes de fechar tarefa).

## 4. Regras
- Cada teste no nível mais baixo que pega o defeito; sem repetir caso de borda entre níveis.
- Teste de regra de negócio nasce antes ou junto do código (TDD, `/tdd`).
- Dependência externa nunca é real nos testes automatizados de PR: usar fake, stub ou servidor de teste. Produção nunca.
- Dados de teste: fixtures JSON gravadas das respostas da Vercel e do GitHub em `DevDeckTests/Fixtures/`, sanitizadas e sem dado pessoal ou token real.
- Flaky: corrigir ou quarentenar com issue em até 1 semana; nunca reexecutar até passar.
- Cobertura: sem gate de cobertura no MVP.
- Teste visual/E2E de tela referencia o protótipo aprovado em `design/telas.md`; sem `swift-snapshot-testing` no MVP (prints revisados manualmente). Os SwiftUI Previews (`#Preview`, alimentados por `DevDeck/Preview/PreviewData.swift` sob `#if DEBUG`, sem tocar Keychain real, defaults do app ou rede) servem como conferência visual rápida durante o desenvolvimento, sem substituir a revisão manual de prints.

## 5. Rastreabilidade

| História (PRD) | Critério de aceite | Teste(s) | Nível |
|---|---|---|---|
| US-01 (Ícone na menu bar) | Ícone mostra verde (tudo certo), vermelho (falha de deploy) ou cinza (sem dados/erro) conforme snapshot do `StatusStore` | `DevDeckTests/StatusStoreTests.swift`, `DevDeckUITests/MenuBarUITests.swift` + revisão manual de prints nos 3 estados | unitário, E2E/visual |
| US-02 (Deploys recentes da Vercel) | Popover exibe deploys recentes dos projetos marcados (de qualquer conta) com estado, branch e horário; deploy visto por duas contas aparece uma vez; erro de uma conta não apaga as outras; sem marcados, aviso; busca filtra por projeto ou branch; clique abre a URL no navegador padrão | `DevDeckTests/VercelClientTests.swift`, `DevDeckTests/StatusStoreTests.swift`, `DevDeckTests/StatusStoreAccountsTests.swift`, `DevDeckTests/StatusStorePartialFailureTests.swift`, `DevDeckTests/APIClientTests.swift`, `DevDeckTests/PopoverAccountsTests.swift`, `DevDeckUITests/MenuBarUITests.swift` | contrato/integração (fixtures), E2E |
| US-03 (Fila de PRs do GitHub) | Popover exibe PRs abertos (`is:pr is:open author:@me` e `review-requested:@me`) dos repositórios marcados, somados aos PRs abertos das organizações marcadas (`is:pr is:open org:<login>`), de todas as contas do GitHub, sem duplicar por URL; sem marcados, aviso; busca filtra por título ou repositório; clique abre a URL no navegador padrão | `DevDeckTests/GitHubClientTests.swift` (query por org), `DevDeckTests/StatusStoreTests.swift` (união sem duplicata), `DevDeckTests/StatusStoreAccountsTests.swift` (PR repetido entre contas), `DevDeckTests/PopoverViewModelTests.swift`, `DevDeckTests/PopoverAccountsTests.swift`, `DevDeckUITests/MenuBarUITests.swift` | contrato/integração (fixtures), E2E |
| US-04 (Notificação nativa em falha) | Deploy monitorado (de qualquer conta) que entra em falha após o primeiro refresh (baseline) dispara notificação nativa uma única vez por deploy ID na sessão com projeto e branch; respeita toggle `notifyOnFailure`, pede permissão no primeiro uso e ignora permissão negada sem falhar; o conteúdo traz commit e autor quando existem (Vercel e EAS) e cai no texto simples sem eles; toque no banner e "Abrir" abrem a URL, "Silenciar projeto" silencia o projeto (uma vez só), projeto silenciado não notifica, e "Reativar" é rascunho até Salvar sem perder o que foi silenciado com os Ajustes abertos | `DevDeckTests/NotificationServiceTests.swift`, `DevDeckTests/NotificationContentTests.swift`, `DevDeckTests/SettingsMutedTests.swift` + validação manual no Mac (banner expandido com os dois botões) | unitário, integração com fakes, manual |
| US-05 (Ajustes, contas, Keychain e login) | Tokens salvos apenas no Keychain com chave por conta (`<serviço>.<uuid>`); adicionar e remover conta é rascunho até Salvar, e remover apaga token e seleção; login confirmado por `GET /user` ou `/v2/user` e token recusado vira "token inválido"; seleção (time, projetos, repositórios, organizações) isolada por conta; migração da versão de conta única vira "Pessoal" sem perda e roda de novo sem duplicar; "Testar" no token confere o login com o token digitado ou salvo, sem gravar, e mostra recusa, permissão, limite e rede em texto; "revelar" mostra o token em uso e some ao reabrir a tela; "copiar" marca o segredo como oculto e transitório (sem Universal Clipboard) e limpa a área de transferência em 60 s se nada mais foi copiado; o resultado de um teste antigo não sobrescreve o do token novo, apagar o campo revelado não traz o token salvo de volta e Aplicar ou remover a conta zera revelar e testes; foto da conta Expo só `https` e renovada ao trocar o token; intervalo (padrão 60 s) persistido e abertura no login configurável | `DevDeckTests/KeychainStoreTests.swift`, `DevDeckTests/SettingsStoreTests.swift`, `DevDeckTests/SettingsViewModelTests.swift`, `DevDeckTests/SettingsViewModelSelectionTests.swift`, `DevDeckTests/SettingsTokenToolsTests.swift`, `DevDeckTests/EASPhotoTests.swift`, `DevDeckTests/AccountModelTests.swift`, `DevDeckTests/AccountMigrationTests.swift`, `DevDeckTests/LoginClientTests.swift` + validação manual no Mac | unitário, integração, contrato, migração, manual |
| US-07 (aba Workflows) | `fetchWorkflowRuns` lê `actions/runs` e filtra só as em andamento; 304 com ETag reaproveita a lista; erro de um repositório vira aviso sem apagar os outros; no máximo 4 repositórios em paralelo; só busca com a aba aberta e respeita o `GitHubBackoff`; contador, vazio, nada marcado e busca no popover | `DevDeckTests/GitHubClientWorkflowTests.swift` (fixture `github_workflow_runs.json`), `DevDeckTests/StatusStoreWorkflowsTests.swift`, `DevDeckTests/PopoverWorkflowsTests.swift` + previews e revisão de prints da D08 | contrato (fixtures), unitário, integração com fakes, visual |
| US-06 (Detalhe da linha expandida) | Vercel: etapas base e finas a partir de `createdAt`, `buildingAt`, `readyAt` e estado; média só de deploys prontos do projeto; log sem marcador conhecido ou com erro cai nas etapas base; log lido só para deploy em andamento ou com erro. GitHub: head sha do PR, check runs do commit, "Checks: N de M", status combinado (falha > rodando > verde). Recolher/expandir uma por vez; botão Abrir chama o `URLOpener` com a URL da linha; linha recolhida não faz chamada extra | `DevDeckTests/BuildLogParserTests.swift`, `DevDeckTests/LineDetailTests.swift`, `DevDeckTests/LineDetailClientTests.swift`, `DevDeckTests/ExpandedLineStoreTests.swift`, `DevDeckTests/LineActionsTests.swift` | unitário, contrato/integração (fixtures), integração com fakes |
| US-08 (aba EAS) | Builds dos projetos marcados, um por projeto, perfil e plataforma; falha nova notifica uma vez e deixa o ícone vermelho; token só no Keychain | `DevDeckTests/EASTests.swift` (fixtures `eas_projects.json`, `eas_builds.json`) + previews | contrato, integração com fakes, visual |
| US-09 (aba Servidores) | HTTP, SFTP e SSH opcionais; chave de host fixada; recusa suspende 15 min; histórico de 24 h; serviço vigiado parado ou ausente deixa o ícone vermelho; métricas só com a linha aberta | `DevDeckTests/ServerTests.swift` (`ServerStoreTests`, `SFTPStoreTests`, `SSHStoreTests`, `ServerMetricsTests`, `ConnectionTestTests`) + conferência manual nos servidores reais | unitário, integração com fakes, manual |

## 6. Comandos

```bash
xcodegen generate                                                                # gera .xcodeproj a partir de project.yml
xcodebuild test -scheme DevDeck -destination 'platform=macOS'                    # unitário + componente + integração + contrato
xcodebuild test -scheme DevDeckUITests -destination 'platform=macOS'             # E2E / UI + acessibilidade
swiftlint --strict                                                               # estático
```

## 7. Pronto (Definition of Done) para PR
- [ ] Testes novos ou alterados cobrem a mudança no nível certo
- [ ] Suíte completa verde no CI
- [ ] Bug corrigido tem teste de regressão
- [ ] Tela nova ou alterada tem protótipo aprovado e teste (E2E/visual/a11y) conforme a tabela da seção 2
- [ ] Este arquivo atualizado se a estratégia mudou

## v2: EAS e servidores — aprovado em 2026-12-18 (Lucas)
- `US-08`: contrato do `EASClient` com fixtures; unitários de baseline e deduplicação da falha de build.
- `US-09`: unitários do `ServerHealthChecker` com HTTP e SFTP falsos (no ar, status 5xx, timeout, autenticação recusada, chave de host trocada) e da cor do ícone; leitura das saídas SSH (válida, com lixo, campo ausente), falha de métricas sem mudar o ícone, estatísticas e descarte do histórico além de 24 h; nenhuma chamada SSH com a linha recolhida e nenhuma nova tentativa durante a suspensão por autenticação recusada. Servidor só SSH: inalcançável ou serviço vigiado parado ou ausente deixa o ícone vermelho; saída do `systemctl` e do `nvidia-smi` (válida, vazia, sem GPU); prefixo de comando aplicado. Conferência manual nos servidores reais.


### Popover v3 (US-10) — aprovado em 2026-12-18 (Lucas)

`PopoverV3Tests`: ordem por estado, contador de aba, gravidade do aviso, comandos SSH (incluindo recusa de texto que viraria shell), persistência do alfinete e leitura do GraphQL de CI. `PopoverViewModelTests`: filtro "Só alertas". Visual: previews por estado e conferência do app instalado contra D13.

## Ordem dos servidores e foto da conta (2026-12-19)

`ServerTests` cobre mover o servidor selecionado e os limites da lista; `AccountAvatarTests` cobre a URL da foto por serviço. A altura do popover é conferida no app instalado.

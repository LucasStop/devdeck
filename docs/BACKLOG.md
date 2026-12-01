# Backlog — DevDeck

Fonte das issues iniciais. `~/.claude/templates/criar-issues.sh` lê este arquivo e cria uma issue por bloco `## `. Depois de criadas, a issue no GitHub é a fonte; este arquivo vira histórico.

Formato do bloco: `## título`, linhas de metadado (`id:` nome curto, `labels: a, b`, `pai: id` vira sub-issue do pai, `depende: id1, id2` vira "bloqueada por"), corpo em Markdown. Id que não existe (bloco removido no perfil) é ignorado. Uma issue por história do [PRD](PRD.md) (título `US-01: ...`, critério de aceite copiado) mais as de fundação abaixo. Issue grande demais para um PR vira duas.

Status: rascunho. Aprovado em AAAA-MM-DD <!-- trocar a data quando o Lucas aprovar a lista -->

## epic: Fundação
id: fundacao
labels: epic

Base do projeto antes de qualquer feature: esteira, estratégia de testes, arquitetura, design system, protótipos e estrutura XcodeGen. Sub-issues abaixo.

## epic: MVP
id: mvp
labels: epic
depende: fundacao

Histórias do MVP (Semana 1: rodando no Mac do Lucas). Cada sub-issue é uma entrega vertical ou história com critério de aceite.

## docs(architecture): arquitetura e partes aprovadas
id: architecture
labels: fundacao
pai: fundacao

Fechar `docs/ARCHITECTURE.md` (partes, fluxos, riscos, questões em aberto) e registrar `aprovada em AAAA-MM-DD`.

Aceite: `docs/ARCHITECTURE.md` sem marcador de pendência e com aprovação datada.

## docs(testing): estratégia de testes aprovada
id: testing
labels: fundacao
pai: fundacao

Revisar `docs/TESTING.md` (matriz por parte, cobertura, comandos), ajustar por risco e registrar `aprovada em AAAA-MM-DD`.

Aceite: `docs/TESTING.md` sem marcador de pendência e com aprovação datada.

## chore(setup): estruturar projeto SwiftUI com XcodeGen e SwiftLint
id: setup
labels: fundacao
pai: fundacao
depende: architecture

Criar `project.yml` (macOS 14+, Swift 6, targets `DevDeck`, `DevDeckTests`, `DevDeckUITests`, assinatura "Sign to Run Locally" com o time pessoal do Lucas), configuração do SwiftLint e estrutura de pastas (`DevDeck/`, `DevDeckTests/`, `DevDeckUITests/`).

Aceite: `xcodegen generate`, `swiftlint --strict` e `xcodebuild test -scheme DevDeck -destination 'platform=macOS'` passam localmente.

## chore(ci): esteira de CI e lefthook rodando
id: ci
labels: fundacao
pai: fundacao
depende: setup

Rodar cada passo do CI localmente, `lefthook install`, ligar o CI em runner macOS no GitHub e marcar como obrigatório no ruleset. Ver `~/.claude/templates/esteira/README.md`.

Aceite: PR de teste passa no CI (XcodeGen, SwiftLint, build e testes); commit com segredo é barrado pelo hook.

## docs(design): design system aprovado
id: design
labels: fundacao, design
pai: fundacao
depende: architecture

Preencher `DESIGN.md` (tokens, tipografia, componentes da menu bar e ajustes, acessibilidade, microcopy) e registrar aprovação.

Aceite: `DESIGN.md` sem marcador de pendência e com aprovação datada.

## docs(design): prototipar e aprovar as telas
id: telas
labels: fundacao, design
pai: fundacao
depende: design

Um protótipo por tela do inventário em `design/telas.md` (ícone da menu bar nos 3 estados, popover `MenuBarView` e janela `SettingsView`), usando os tokens do `DESIGN.md`. Tela só vira implementação depois de aprovada.

Aceite: toda tela do MVP com protótipo (estados padrão, vazio, carregando e erro) e data de aprovação em `design/telas.md`.

## feat(security): armazenar tokens do GitHub e Vercel no Keychain
id: keychain
labels: feature, security
pai: mvp
depende: setup, ci, testing, architecture

Implementar protocolo `KeychainStore` e implementação sobre o `Security` framework do macOS para salvar, ler e remover os tokens pessoais da Vercel e do GitHub, sem jamais gravar em arquivo, `UserDefaults` ou log.

Aceite: salvar, ler e apagar tokens funciona via protocolo com testes unitários usando fake; gitleaks e revisão confirmam zero token em arquivo ou log.

## feat(networking): implementar APIClient, VercelClient e GitHubClient com fixtures
id: clientes-api
labels: feature
pai: mvp
depende: keychain

Implementar `APIClient` atrás de protocolo HTTP (`URLSession`), modelos `Codable` tipados e clientes `VercelClient` (lista de projetos da conta e deploys recentes por projeto: estado, branch e horário) e `GitHubClient` (busca `is:pr is:open author:@me` e `review-requested:@me`, sem filtro por repo), tratando erros HTTP (401, 403, 429, 5xx).

Aceite: testes de contrato/integração para Vercel e GitHub passam usando respostas gravadas (fixtures JSON), sem chamadas de rede reais.

## US-01: ícone de estado na menu bar (verde, vermelho, cinza)
id: us-01
labels: feature
pai: mvp
depende: clientes-api, telas

Como desenvolvedor no Mac, quero ver um ícone na menu bar indicando o estado geral dos deploys, para saber num olhar se há falha.

Implementar `StatusStore`, `PollingScheduler` (intervalo configurável, padrão 60 s) e o item na menu bar (`MenuBarExtra`) refletindo o estado agregado.

Aceite: dado que o app está rodando na menu bar, quando todos os deploys monitorados estão saudáveis o ícone fica verde; quando há falha fica vermelho; quando não há tokens, dados ou a consulta falha fica cinza, com rótulo de acessibilidade correspondente.

## US-02: exibir deploys recentes da Vercel no popover
id: us-02
labels: feature
pai: mvp
depende: us-01, telas

Como desenvolvedor, quero ver os deploys recentes da Vercel por projeto ao abrir a menu bar, para acompanhar estado, branch e horário sem abrir o navegador.

Implementar a seção de deploys da Vercel na `MenuBarView` (em PR separado da `us-03`) conforme protótipo aprovado em `design/telas.md`, cobrindo estados padrão, carregando, vazio e erro, com clique abrindo a URL do deploy no navegador padrão.

Aceite: dado que o token da Vercel e projetos monitorados estão configurados, quando abro o popover, então vejo os deploys recentes com projeto, estado, branch e horário e posso clicar num deploy para abrir a URL no navegador padrão; sem dados ou em erro, vejo mensagem clara e ação de recarregar.

## US-03: exibir fila de PRs do GitHub no popover
id: us-03
labels: feature
pai: mvp
depende: us-01, telas

Como desenvolvedor, quero ver na menu bar os PRs abertos por mim e os pedidos de review no GitHub, para priorizar revisões sem alternar de ferramenta.

Implementar a seção de PRs do GitHub na `MenuBarView` (em PR separado da `us-02`) conforme protótipo aprovado em `design/telas.md`, usando a busca `is:pr is:open author:@me` e `review-requested:@me` sem filtro por repo, com estados padrão, carregando, vazio e erro e clique abrindo a URL do PR no navegador padrão.

Aceite: dado que o token do GitHub está configurado, quando abro o popover, então vejo a lista de PRs abertos (`is:pr is:open author:@me` e `review-requested:@me`, sem filtro por repo) e posso clicar num PR para abrir a URL no navegador padrão; sem PRs ou em erro, vejo estado vazio ou erro acionável.

## US-04: notificação nativa quando um deploy falha
id: us-04
labels: feature
pai: mvp
depende: us-01

Como desenvolvedor, quero receber uma notificação nativa do macOS quando um deploy falhar, para agir rápido sem ficar olhando o ícone.

Implementar `NotificationService` (`UserNotifications`) acionado pelo `StatusStore` apenas quando um deploy novo entra em estado de falha, evitando notificações repetidas para o mesmo deploy ID.

Aceite: dado que a permissão de notificação foi concedida, quando um deploy monitorado muda para falha, então o macOS exibe uma notificação nativa com projeto e branch uma única vez para aquele deploy; testes unitários validam a detecção e deduplicação.

## US-05: tela de ajustes (tokens, projetos monitorados, intervalo e abrir no login)
id: us-05
labels: feature
pai: mvp
depende: keychain, us-01, telas

Como desenvolvedor, quero configurar tokens, projetos monitorados, intervalo de atualização e abertura no login, para adaptar o DevDeck ao meu ambiente.

Implementar `SettingsStore` (`UserDefaults` + `SMAppService`) e `SettingsView` conforme protótipo aprovado em `design/telas.md`, carregando a lista de projetos da Vercel pela API para seleção e gravando tokens apenas no `KeychainStore`.

Aceite: dado que abro os Ajustes, quando salvo tokens da Vercel e GitHub, escolho os projetos monitorados na lista carregada pela API da Vercel, ajusto o intervalo (padrão 60 s) e marco abrir no login, então os tokens vão apenas para o Keychain, as preferências persistem entre reinícios e o polling passa a usar o novo intervalo.

## docs(readme): documentar instalação, permissões e validar definição de pronto do MVP
id: readme-e-release
labels: docs, release
pai: mvp
depende: us-02, us-03, us-04, us-05

Escrever `README.md` com instruções de build, instalação em `~/Applications/DevDeck.app` e permissões necessárias (Keychain, Notificações, Login Item). Validar no Mac: abertura no login, consumo < 1% de CPU parado e revisão manual de prints da menu bar nos 3 estados.

Aceite: `README.md` completo, app instalado em `~/Applications/DevDeck.app` abrindo no login com < 1% de CPU parado e prints dos 3 estados revisados manualmente.

## spike(cota): avaliar fonte local confiável de uso da cota (Claude Code e AGY)
id: spike-cota
labels: spike
depende: architecture

Spike com timebox de 1 dia (fora do caminho crítico do MVP) para investigar se existe fonte local confiável dos dados de uso de cota do Claude Code e do AGY (conforme `docs/decisoes.md`). Se não houver fonte confiável, registrar a decisão e retirar do escopo.

Aceite: nota de resultado registrada em `docs/decisoes.md` em até 1 dia (viável com fonte documentada ou descartado do escopo).

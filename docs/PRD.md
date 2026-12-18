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
| US-01 | ícone de estado na menu bar (verde, vermelho, cinza) | dado que o app está rodando na menu bar, quando todos os deploys monitorados estão saudáveis o ícone fica verde; quando há falha fica vermelho; quando não há tokens, dados ou a consulta falha fica cinza, com rótulo de acessibilidade correspondente. |
| US-02 | exibir deploys recentes da Vercel no popover | dado que pelo menos uma conta da Vercel tem token e um projeto marcado em Ajustes (de qualquer conta), quando abro a aba Vercel do popover, então vejo os deploys recentes dos projetos marcados com projeto, estado, branch e horário, e posso clicar num deploy para abrir a URL no navegador padrão; sem projeto marcado, vejo o aviso "Nenhum projeto marcado. Escolha em Ajustes."; a busca filtra a aba ativa por nome do projeto ou branch; sem dados ou em erro, vejo mensagem clara e ação de recarregar. |
| US-03 | exibir fila de PRs do GitHub no popover | dado que pelo menos uma conta do GitHub tem token e há repositórios ou organizações marcados em Ajustes, quando abro a aba GitHub do popover, então vejo, somados entre as contas, os PRs abertos (`is:pr is:open author:@me` e `review-requested:@me`) dos repositórios marcados, somados a todos os PRs abertos das organizações marcadas (`is:pr is:open org:<login>`), sem duplicar, e posso clicar num PR para abrir a URL no navegador padrão; sem repositório nem organização marcados, vejo o aviso "Nenhum repositório marcado. Escolha em Ajustes."; a busca filtra a aba ativa por título ou repositório; sem PRs ou em erro, vejo estado vazio ou erro acionável. |
| US-04 | notificação nativa quando um deploy falha | dado que a opção "Notificar quando um deploy falhar" está ligada (padrão) e a permissão de notificação foi concedida (pedida no primeiro uso; negada não quebra o app), quando um deploy monitorado (em qualquer conta) entra em falha após o primeiro refresh (baseline), então o macOS exibe uma notificação nativa com projeto e branch uma única vez por deploy ID na sessão; testes unitários validam detecção, baseline, deduplicação, toggle desligado e várias contas. |
| US-05 | tela de ajustes (contas, tokens, projetos monitorados, intervalo e abrir no login) | dado que abro os Ajustes (abas Geral, GitHub e Vercel), quando adiciono ou removo contas do GitHub e da Vercel, salvo tokens e rótulos por conta, escolho o time da Vercel (ou conta pessoal), marco projetos na lista carregada da Vercel, repositórios e organizações na lista carregada do GitHub, ajusto o intervalo (padrão 60 s), marco abrir no login e ligo ou desligo a notificação de falha (padrão ligada), então os tokens vão apenas para o Keychain (uma chave por conta), cada conta guarda a própria seleção, o login é confirmado com GET /user (GitHub) ou /v2/user (Vercel) e token recusado aparece como "token inválido" na conta, as preferências persistem entre reinícios, tudo começa desmarcado, o polling passa a usar o novo intervalo, e na primeira abertura o token e as seleções antigas viram a conta "Pessoal" de cada serviço sem perda. Com duas ou mais contas no mesmo serviço, a linha mostra o rótulo da conta de origem e o erro de uma conta aparece como aviso sem apagar as outras. |
| US-06 | detalhe da linha expandida (etapas do build e checks do PR) | dado que o popover mostra deploys ou PRs, quando toco numa linha, então ela expande (ou recolhe; só uma por vez, nas duas abas) e mostra: na Vercel, estado, tempo no estado, média dos deploys prontos já carregados e as etapas Na fila, Build e Pronto ou Falhou, com barra proporcional; com o log do build lido, as etapas finas Clonando e instalando, Build, Deploy e Verificações; no GitHub, "Checks: N de M" com o tempo e a lista de check runs do head do PR, com o status combinado CI rodando, CI verde ou CI falhou; em ambos, botão "Abrir" que abre a URL no navegador padrão; log ou checks que não carregam não mostram erro extra além do texto da área expandida, e a linha recolhida não gera chamada extra. |
| US-07 | aba Workflows com execuções de GitHub Actions em andamento | dado que pelo menos uma conta do GitHub tem token e há repositórios marcados em Ajustes (os mesmos da fila de PRs), quando abro a aba Workflows do popover, então vejo, somadas entre as contas, as execuções de workflow em andamento (na fila, esperando ou rodando) desses repositórios, com workflow, repositório, branch, evento e há quanto tempo rodam, e posso clicar numa execução para abrir a URL no navegador padrão; o contador da aba mostra quantas estão em andamento; sem execução em andamento vejo "Nenhum workflow em andamento."; sem repositório marcado vejo "Nenhum repositório marcado. Escolha em Ajustes."; erro de um repositório aparece como aviso sem apagar os outros; organizações marcadas não entram (o GitHub não tem listagem de execuções por organização); a aba só busca enquanto está aberta e o ícone da menu bar não muda; a busca filtra por workflow, repositório ou branch. |
| US-08 | aba EAS com builds recentes (aprovada em 2026-12-18) | dado que há token da Expo no Keychain e projetos marcados em Ajustes, quando abro a aba EAS, então vejo os builds recentes com projeto, perfil, plataforma, estado e horário, e clicar abre a URL do build; build que passa a falhar deixa o ícone vermelho e notifica uma vez, como na Vercel. |
| US-09 | aba Servidores com health check HTTP e SFTP, gráficos e métricas (aprovada em 2026-12-18) | dado que há servidores cadastrados (os dois servidores acompanhados), quando o ciclo de atualização roda, então cada um mostra o resultado HTTP (2xx ou 3xx é no ar, com código e tempo) e SFTP (conecta, autentica e lista a pasta, sem gravar), com a causa da falha em texto; qualquer falha deixa o ícone vermelho; senhas e chaves ficam só no Keychain. Cada linha mostra o gráfico do tempo de resposta; expandida, mostra as últimas 24 h (mínimo, média, máximo e disponibilidade). Com métricas por SSH ligadas no servidor, mostra também carga, memória, disco de `/` e tempo ligado; falha nas métricas aparece como "métricas indisponíveis" e não muda o ícone; sem limiares de alerta. Cada servidor liga só as verificações que tem (HTTP, SFTP, SSH). Um servidor só SSH (acessível por VPN) mostra se está alcançável, os serviços vigiados (ex.: runners de CI) e as métricas, com temperatura e uso da GPU quando houver; fora do ar ou serviço vigiado parado deixa o ícone vermelho. Nos Ajustes, "Testar conexão" experimenta o servidor em edição sem salvar e mostra o resultado; "Aplicar" salva sem fechar a janela. |

## Implementation Decisions
- Plataforma e stack: SwiftUI, Swift 6, macOS 14+, Keychain, UserNotifications
- Partes do sistema: ver [ARCHITECTURE.md](ARCHITECTURE.md).
- Decisões técnicas e de produto: ver [decisoes.md](decisoes.md).

## Design Decisions
- Design system: [../DESIGN.md](../DESIGN.md). Telas e aprovação: [../design/telas.md](../design/telas.md).
- <PREENCHER: decisões de experiência: plataforma, tema claro/escuro, idiomas>

## Testing Decisions
- Estratégia e matriz por parte: [TESTING.md](TESTING.md).
- Foco em testes unitários e de integração/contrato com fakes e fixtures (`StatusStore`, `VercelClient`, `GitHubClient`), sem gate de cobertura e sem `swift-snapshot-testing` no MVP (prints revisados manualmente).

## Out of Scope
- Pendências, widgets, uso da cota. EAS e health check entram na v2 (US-08, US-09).

## Further Notes
- Marco: Semana 1 — DevDeck MVP rodando no Mac. Marco v2: Semana 4 — DevDeck v2 com EAS e health check. Pronto quando: usado por 1 semana seguida no trabalho real.

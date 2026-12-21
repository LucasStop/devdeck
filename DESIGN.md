# DevDeck — DESIGN.md

Design system do projeto. É a fonte única de identidade visual e de padrões de interface: o `/frontend-design` e o `/impeccable` leem este arquivo antes de gerar UI. Regras globais em `~/.claude/CLAUDE.md` valem; aqui só o que é deste repo.

Regra de fluxo: nenhuma tela é implementada antes de ter protótipo aprovado pelo Lucas (ver [Fluxo de protótipo e aprovação](#fluxo-de-protótipo-e-aprovação) e [design/telas.md](design/telas.md)). Mudança em token ou componente atualiza este arquivo no mesmo PR.

Status do design system: aprovado em 2026-12-01

**Decisão (2026-12-01):** visual nativo Apple, sem cor de marca. Tokens = cores semânticas do sistema (`Color(.label)`, `.secondaryLabel`, `.systemGroupedBackground`, `Color.accentColor` azul, `.green`/`.red`/`.orange` para estado), tipografia SF Pro com Dynamic Type (`.largeTitle`, `.headline`, `.body`, `.footnote`), componentes SwiftUI padrão. Modo escuro automático pelo sistema. Fonte no Figma: kit oficial "macOS 27" ([protótipo](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf)). As tabelas abaixo foram preenchidas em 2026-12-21 com o que o código realmente usa; o que não se aplica está marcado N/A.
Sem UI própria (CLI, API, biblioteca): manter só as seções que existirem (saída de terminal, mensagens, docs, e-mails) e marcar as demais como "N/A".

## 1. Brand
- Produto: app de menu bar no Mac que mostra, num olhar, o status dos deploys da Vercel, dos builds do EAS e a fila de PRs do GitHub.
- Público: o próprio Lucas, uso diário no desktop, em olhadas de segundos.
- Personalidade: discreto, nativo, direto, confiável.
- Conceito visual: pilha de cards ("deck") em grafite; o ponto verde no card da frente é o estado "ok" do próprio app. Sem cor de marca: o verde é o mesmo `.green` do estado.
- Referências que gosto: ícones de utilitários do macOS (squircle com gradiente sutil e um símbolo claro); SF Symbols para o glifo da menu bar.
- Anti-referências: ícone que parece upload, impressora ou drive; gradiente chamativo; cor de marca que compete com os estados verde, vermelho e cinza.
- Logo / ícone: ícone do app em [design/brand/devdeck-icon.svg](design/brand/devdeck-icon.svg) (fonte) e [devdeck-icon-1024.png](design/brand/devdeck-icon-1024.png); aplicado em `DevDeck/Assets.xcassets/AppIcon.appiconset`. Fundo: só o squircle grafite (gradiente `#3A3D45` para `#121317`), nunca sobre cor. Tamanho mínimo legível: 16 pt (no menor tamanho vale só a silhueta das camadas). Área livre: 100/1024 em cada lado, já embutida no arquivo. O glifo da menu bar não usa o ícone: é o template em `MenuBarStatusIcon.swift` (3 estados), tingido pelo sistema.

## 2. Princípios de design
- Mostrar o problema primeiro, sem virar dashboard: o que pede atenção vem no topo, no contador e na cor; o que está certo fica quieto.

## 3. Tokens

Não há arquivo de tokens: o app usa só cores e fontes semânticas do sistema (SwiftUI), que o macOS ajusta sozinho entre claro e escuro; não há hex nem valor de cor literal no código. O que o código fixa é o mapa de estado em `RowState.color` (`DevDeck/Views/PopoverLines.swift`) e os ícones em `Assets.xcassets`. Este arquivo documenta; o código é a implementação. Componente nunca usa valor literal, só token.

### 3.1 Cor
Camada primitiva (paleta) e camada semântica (uso). Componentes só consomem a semântica.

| Token semântico | Valor no código (claro e escuro) | Uso |
|---|---|---|
| `foreground` | `.primary` | Título da linha, texto principal |
| `muted` | `.secondary`; `.primary` a 65% no subtítulo da linha | Tempo, rótulos, metadados |
| `primary` | `Color.accentColor` (azul do sistema) | Aba ativa, foco, alfinete, ação principal |
| `success` | `.green` | Pronto, ok, conectado |
| `warning` | `.orange` | Rodando, limite de uso, contador sem falha |
| `danger` | `.red` | Falhou, token inválido, métrica acima de 80%, contador com falha |
| `pending` | `.secondary` | Na fila, neutro |
| `background`, `surface`, `border`, `focus-ring`, `disabled` | do sistema (material do popover, `Form` agrupado dos Ajustes, anel e desabilitado nativos) | Sem token próprio: valem os do macOS |
| `info` | N/A | Não há estado informativo com cor própria |

- Dark mode: sim, automático (segue o sistema). Como só há cores semânticas, os dois modos têm a mesma hierarquia sem tokens por tema.
- Contraste: texto >= 4,5:1 (3:1 para texto grande e ícones de UI) contra o fundo, nos dois modos. Cor nunca é o único sinal de estado (acompanhar de ícone ou texto).
- Dados/gráficos: Swift Charts (tempo de resposta e métricas dos servidores), na cor do estado ou da métrica; sem paleta categórica.

### 3.2 Tipografia
- Fonte: SF Pro, a do sistema, em todo o app (sem fonte própria) · Mono: só dígitos tabulares (`.monospacedDigit()`) em números que mudam, como o intervalo.
- Carregamento: fonte do sistema, sem arquivo de fonte. Tamanhos pelos estilos semânticos do SwiftUI (Dynamic Type).

| Estilo | SwiftUI | Uso |
|---|---|---|
| título da linha | `.body.weight(.semibold)`, até 2 linhas | Projeto, PR, build, servidor |
| subtítulo da linha | `.caption`, `.primary` a 65%, 1 linha | Branch e estado, repositório, conta |
| tempo e metadado | `.caption`, `.secondary` | "há 2 min", "na fila", idade da checagem |
| contador e selo | `.caption`/`.caption2` em negrito | Número nas abas, glifo de estado |
| texto dos Ajustes | padrão do `Form` agrupado | Rótulos, campos, botões |

- Medida de linha: N/A (linhas curtas e fixas, sem texto corrido). Sem tracking próprio; pesos só regular, médio e semibold/negrito.

### 3.3 Espaçamento e layout
- Grid base: 2 pt; escala usada: 2, 4, 6, 8, 10 e 12 pt (8 é a mais comum). Sem número mágico fora da escala.
- Popover: 440 pt de largura (conteúdo de 424 pt) · Ajustes: 760 pt de largura mínima e 560 pt de altura mínima, com lista de 230 pt à esquerda e detalhe à direita (D14, D15) · Sem colunas nem gutter além disso.
- Breakpoints: N/A (janela de tamanho fixo no Mac). Abordagem: desktop.
- Densidade: compacta (olhadas de segundos). Alvo de clique: o dos controles do macOS; os 44 pt são de toque e não se aplicam.

### 3.4 Forma e elevação
- Raio: 6 pt (a maioria dos fundos e destaques) e 8 pt (poucos blocos); o resto é dos controles do sistema · Borda: a do sistema.
- Sombra/elevação: nenhuma própria; o popover e as janelas usam a do sistema.
- Z-index: N/A (sem camadas sobrepostas além de diálogo e notificação do sistema).

### 3.5 Movimento
- Durações: 200 ms com `easeOut` na abertura do nome dos botões de ícone (`ExpandingIconButton`); fora isso o app não anima por conta própria · Easing: `easeOut`.
- Movimento só comunica mudança de estado ou relação espacial. Respeitar `prefers-reduced-motion` (ou "Reduzir movimento" no SO).

### 3.6 Iconografia e imagem
- Biblioteca de ícones: SF Symbols para estado (`xmark`, `circle.lefthalf.filled`, `circle`, `checkmark`, `minus`) e ações (`pin.fill`, `eye`, `doc.on.doc`, `checkmark.shield`); marcas dos serviços como imagesets template (ver Ícones das abas) · Tamanhos: 11 pt nas abas do popover, 16 pt nos botões de ícone · Traço: o do SF Symbol.
- Imagens/ilustração: só a foto da conta (círculo, `AsyncImage`; inicial do nome quando não há foto) e o ícone do app. Sem ilustração. Todo ícone com texto ou rótulo de acessibilidade.

## 4. Componentes

Todo componente documenta: anatomia, variantes, tamanhos, estados e comportamento. Estados obrigatórios: padrão, hover, foco visível, ativo/pressionado, desabilitado, carregando, erro, vazio (quando faz sentido).

| Componente | Variantes | Tamanhos | Estados cobertos | Código | Teste |
|---|---|---|---|---|---|
| Botão | padrão (bordered), principal (`.borderedProminent`: Testar, Salvar), de ícone com tooltip (`SettingsIconButton`), de ícone que abre o nome ao passar o mouse (`ExpandingIconButton`: Revelar, Copiar, Testar) | tamanho do sistema | padrão, hover (o nome abre), desabilitado, carregando (Testar desabilita) | `DevDeck/Views/SettingsIconButton.swift`, `DevDeck/Views/ExpandingIconButton.swift` | previews + revisão de prints |
| Campo de texto | padrão, token (`SecureField` que vira `TextField` ao revelar, com Revelar, Copiar e Testar), com ajuda | md | padrão, foco, erro (resultado do Testar), desabilitado | `DevDeck/Views/SettingsTokenField.swift` | unitário (view model) + previews |
| Seleção (select, checkbox, radio, switch) | checkbox (lista de Ajustes), picker de time (Ajustes), barra de abas própria (abas do popover, cada aba divide a largura igualmente) | | padrão, foco, desabilitado, vazio ("nada marcado"), carregando, erro | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + a11y |
| Campo de busca | com ícone de lupa, texto de apoio por aba | md | padrão, foco, sem resultado | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + a11y |
| Linha expansível (D06) | recolhida, expandida (fundo de destaque; área com resumo, barra, etapas e botão Abrir) | | padrão, expandida, foco, carregando ("Carregando checks…"), erro ("Não deu para buscar os checks."), vazio ("Nenhum check neste commit.") | `DevDeck/Views/PopoverLines.swift`, `DevDeck/Views/LineDetailViews.swift` | componente + E2E/a11y |
| Linha de workflow (D08) | execução rodando (glifo play.fill) e na fila/esperando (glifo clock), selo laranja (rodando) ou cinza (na fila), título do workflow, subtítulo "repositório · branch · evento" (+ rótulo da conta com 2+ contas) e tempo à direita ("2 min" ou "na fila") | | padrão, foco, vazio ("Nenhum workflow em andamento."), nada marcado ("Nenhum repositório marcado. Escolha em Ajustes."), carregando ("Consultando…"), erro (bloco com Abrir Ajustes e Tentar de novo), erro parcial (aviso vermelho por repositório acima da lista), sem resultado | `DevDeck/Views/PopoverLines.swift` (`WorkflowLineView`), `DevDeck/Views/PopoverViewModel+Workflows.swift` | unitário (view model) + previews + revisão de prints |
| Link | N/A (abrir página é botão ou toque na linha) | | | | |
| Cartão / painel | `MetricCard` (servidor), bloco agrupado dos Ajustes | | normal, acima de 80% (vermelho) | `DevDeck/Views/ServerMetricsViews.swift` | previews + revisão de prints |
| Tabela / lista | lista do popover com altura do conteúdo até o que cabe na tela; checkboxes de Ajustes com mínimo de 180 pt, sem altura fixa; lista de organizações sem rolagem (altura das linhas) | | vazio, carregando, erro, sem resultado, nada marcado | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + E2E/a11y |
| Lista de contas (seleção de conta, D07) | linha com avatar (círculo), nome (login ou rótulo), subtítulo "rótulo · token" (GitHub: "rótulo · token classic") e estado do token; selecionada com fundo de destaque | | padrão, selecionada, token salvo ("✓ token salvo", prototipado); token inválido ("token inválido", em vermelho), sem token, token não salvo e vazio (sem conta) são da implementação, não prototipados | `DevDeck/Views/SettingsAccounts.swift` | componente + a11y |
| Navegação (barra, abas, breadcrumb) | abas do popover, barra própria de largura total em `DevDeck/Views/PopoverHeader.swift` (Vercel, GitHub, EAS e Servidores, com contador só do que pede atenção: vermelho com falha, laranja sem; Workflows é um chip dentro de GitHub; popover de 440 pt) e abas de Ajustes (Geral, GitHub, Vercel, EAS, Servidores) | | ativo | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + E2E |
| Modal / diálogo / popover | popover da barra de menus (440 pt), `confirmationDialog` "Remover conta?" | | padrão | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + E2E |
| Toast / alerta / banner | `PopoverNoticeBanner` (acima da lista); notificação nativa de falha com commit, autor e ações (D05 v2) | | erro (vermelho, "Corrigir conta"), limite de uso (laranja), notificação expandida | `DevDeck/Views/PopoverHeader.swift`, `DevDeck/Services/NotificationService.swift` | unitário + previews + validação manual |
| Avatar / selo / tag | `AccountAvatar` (círculo, foto ou inicial, 22 e 36 pt), `IconBadge` (selo de estado) | | com foto, inicial | `DevDeck/Views/AccountAvatar.swift`, `DevDeck/Views/PopoverLines.swift` | previews + unitário |

Por componente, registrar em `design/components.md` (ou Storybook) a anatomia e a regra de uso; o que não tiver variante documentada não existe.

## 5. Padrões de interface
- Linha expansível (popover, D06): toque expande ou recolhe; uma linha expandida por vez, nas duas abas. Barra de etapas com cores do estado (verde ok, laranja rodando, vermelho falha, cinza pendente) e sempre com glifo e texto ao lado (cor nunca sozinha). Expandida mostra o botão "Abrir". Sem chamada extra para linha recolhida.
- Formulários: rótulo sempre visível, validação ao sair do campo, mensagem de erro ao lado do campo e acionável, foco vai para o primeiro erro.
- Feedback: banner no topo da lista para erro de conta e limite de uso (`PopoverNoticeBanner`); texto ao lado do controle para o resultado de uma ação (Testar token, Testar conexão); notificação nativa só para falha nova; sem toast. Ação destrutiva pede confirmação (`confirmationDialog`).
- Carregamento: texto no lugar do conteúdo ("Consultando…", "Carregando checks…", "Carregando repositórios…") e barra de andamento quando há estimativa; sem skeleton.
- Contas (Ajustes, D07): a lista de contas fica no topo de cada aba de serviço. Adicionar e remover mexem no rascunho e só valem no Salvar; remover pede confirmação ("Remover conta?"). O token nunca volta para o campo: depois de salvo, o campo fica vazio e a lista mostra o estado. Rótulo livre por conta, com "Pessoal" como padrão da conta migrada.
- Estado vazio: explica o que é a área e oferece a próxima ação.
- Estado de erro: diz o que houve, o que fazer e permite tentar de novo. Quando a causa é permissão (SSO ou política da organização), não manda tentar de novo: diz que o token não tem acesso e que é preciso autorizá-lo na organização ou gerar outro. Falha de uma parte (uma organização) vira aviso acima da lista, sem apagar o resto.
- Navegação: popover com quatro abas e profundidade 1 (a linha expande no lugar); Ajustes com abas Geral, GitHub, Vercel, EAS e Servidores, lista à esquerda e detalhe à direita; a ação principal de cada tela fica no rodapé (Salvar) ou na própria linha.
- Tabelas e listas: o que pede atenção sobe (falha, rodando, fila, ok), em todas as abas; busca por aba no popover; "Só alertas" filtra; sem paginação; seleção por caixa de marcar nos Ajustes.
- Responsividade: N/A (janelas de tamanho fixo); a lista do popover cresce até a altura da tela visível menos 200 pt (mínimo 360 pt) e rola acima disso.

## 6. Acessibilidade
- Meta: WCAG 2.2 AA.
- Navegação completa por teclado, ordem de foco lógica, foco sempre visível.
- Semântica correta (landmarks, headings em ordem, rótulos, `aria-*` só onde o HTML nativo não resolve). Em app nativo: rótulos de acessibilidade e Dynamic Type.
- Alvos de toque e clique com tamanho mínimo; texto redimensionável até 200% sem perda.
- Verificação: axe-core no CI nos componentes e telas, mais passada manual de teclado e leitor de tela antes de release (ver `docs/TESTING.md`).

## 7. Conteúdo e microcopy
- Idioma da UI: pt-BR · Tratamento: "você" · Tom: direto e curto, sem exclamação nem humor.
- Mensagens: curtas, no ativo, sem culpar o usuário; erro diz causa e próximo passo.
- Formatos: tempo relativo em português ("agora", "há 2 min"), sem datas absolutas na lista; moeda N/A; números inteiros, com unidade ("60 s", "80%"). Capitalização de botões e títulos: só a primeira letra maiúscula, sem ponto final.
- Internacionalização: só pt-BR; as strings ficam no código das views, sem catálogo de tradução.

## 8. Regras (anti "AI slop")
- Sem degradê arco-íris, emoji decorativo ou glassmorphism sem propósito.
- Sem cartão dentro de cartão, sem sombra em tudo, sem ícone genérico para preencher espaço.
- Um único primário por tela; hierarquia clara entre primário, secundário e terciário.
- Espaçamento consistente com a escala; sem números mágicos.
- Sem cor de marca: verde, laranja, vermelho e cinza dos estados são os do sistema e valem no app todo; o azul é só o `accentColor` do sistema.
- Estado nunca só por cor: glifo e texto acompanham (`IconBadge`, contadores).

## Fluxo de protótipo e aprovação

Nenhuma tela é desenvolvida sem protótipo aprovado. O inventário e o status de cada tela ficam em [design/telas.md](design/telas.md); o passo a passo em [design/README.md](design/README.md).

1. Definir a tela a partir de uma história do `docs/PRD.md`.
2. Prototipar usando só tokens e componentes deste arquivo. Ferramenta: Figma (Team PUCPR).
3. Cobrir os estados (padrão, vazio, carregando, erro) e os breakpoints/plataformas do projeto.
4. Lucas revisa e aprova; a data e o link entram em `design/telas.md`.
5. Só então implementar. A implementação é comparada com o protótipo (captura em `design/screenshots/`) e o teste visual/E2E da tela referencia o aprovado.
6. Componente ou token novo exigido pela tela entra neste arquivo antes (ou junto) e passa pela mesma aprovação.

## Referências visuais
- Figma (Team PUCPR): [arquivo do DevDeck](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf), com Telas, Identidade visual e Componentes; inventário e aprovação de cada tela em [design/telas.md](design/telas.md).

## Histórico
- 2026-12-01: criação do design system; decisão de visual nativo Apple, sem cor de marca; ícone A (pilha de cards).
- 2026-12-21: tabelas de cor, tipografia, espaço, forma, movimento e iconografia preenchidas com o que o código já usa; paleta própria da avaliação de design (graphite e azul) avaliada e não adotada, por conflitar com a decisão de não ter cor de marca.

## Ícones das abas

Vercel (círculo), GitHub, GitHub Actions e Expo: imagesets template em `Assets.xcassets`, desenhos do Simple Icons (CC0). Servidores usa SF Symbol. 11 pt no popover. Nos Ajustes, as variantes `Tab*` têm margem no `viewBox`, porque a barra estica a imagem.

## Componentes da aba Servidores

- `ConnectionTestRow` (Ajustes): botão "Testar conexão" e resultado ao lado. Estados: sem teste, testando (botão desabilitado), conectado (verde, ✓) e falha (vermelho, ✕). "Aplicar" salva sem fechar a janela e aparece em todas as abas, entre Cancelar e Salvar.
- `ServerLineView`: estado em glifo e texto, gráfico curto quando há HTTP e idade da checagem. Estados: no ar, falhou, expandida.
- `ResponseChart` (Swift Charts): com dados ou vazio; com eixos só no detalhe.
- `ServerMetricsView` (rótulo, `ProgressView` e valor): lendo, indisponível e lidas.


## Componentes do popover v3

| Componente | Estados |
|---|---|
| `PopoverTabPicker` | selecionada ou não; sem contador, contador laranja, contador vermelho |
| `PopoverChip` | ligado, desligado (chips PRs e Workflows, "Só alertas") |
| `IconBadge` | falha (xis vermelho), rodando (meio círculo laranja), na fila (círculo cinza), ok (check verde), neutro (traço) |
| `LineBody` | título em até 2 linhas, com ou sem barra de andamento e tempo |
| `PopoverNoticeBanner` | token recusado ou erro (vermelho, "Corrigir conta"), limite de uso (amarelo) |
| `MetricCard` | normal, acima de 80% (vermelho) |
| Linha de servidor | recolhida, expandida, fixada (alfinete azul) |

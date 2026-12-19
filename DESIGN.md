# DevDeck — DESIGN.md

Design system do projeto. É a fonte única de identidade visual e de padrões de interface: o `/frontend-design` e o `/impeccable` leem este arquivo antes de gerar UI. Regras globais em `~/.claude/CLAUDE.md` valem; aqui só o que é deste repo.

Regra de fluxo: nenhuma tela é implementada antes de ter protótipo aprovado pelo Lucas (ver [Fluxo de protótipo e aprovação](#fluxo-de-protótipo-e-aprovação) e [design/telas.md](design/telas.md)). Mudança em token ou componente atualiza este arquivo no mesmo PR.

Status do design system: aprovado em 2026-12-01

**Decisão (2026-12-01):** visual nativo Apple, sem cor de marca. Tokens = cores semânticas do sistema (`Color(.label)`, `.secondaryLabel`, `.systemGroupedBackground`, `Color.accentColor` azul, `.green`/`.red`/`.orange` para estado), tipografia SF Pro com Dynamic Type (`.largeTitle`, `.headline`, `.body`, `.footnote`), componentes SwiftUI padrão. Modo escuro automático pelo sistema. Fonte no Figma: kit oficial "macOS 27" ([protótipo](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf)). As seções abaixo com `<PREENCHER>` ficam N/A enquanto essa decisão valer.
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

Tokens vivem em código em `<PREENCHER: caminho, ex.: src/styles/tokens.css | tailwind.config.ts | Assets.xcassets>`. Este arquivo documenta; o código é a implementação. Componente nunca usa valor literal, só token.

### 3.1 Cor
Camada primitiva (paleta) e camada semântica (uso). Componentes só consomem a semântica.

| Token semântico | Claro | Escuro | Uso |
|---|---|---|---|
| `background` | <#hex> | <#hex> | Fundo da página |
| `surface` | <#hex> | <#hex> | Cartões, painéis, popovers |
| `surface-raised` | <#hex> | <#hex> | Modais, menus, elementos elevados |
| `foreground` | <#hex> | <#hex> | Texto principal |
| `muted` | <#hex> | <#hex> | Texto secundário, metadados |
| `border` | <#hex> | <#hex> | Divisórias e bordas |
| `primary` | <#hex> | <#hex> | Ação principal, links, foco |
| `primary-hover` | <#hex> | <#hex> | Hover e active do primário |
| `primary-foreground` | <#hex> | <#hex> | Texto sobre o primário |
| `success` | <#hex> | <#hex> | Confirmação |
| `warning` | <#hex> | <#hex> | Atenção |
| `danger` | <#hex> | <#hex> | Erro, ação destrutiva |
| `info` | <#hex> | <#hex> | Informação neutra |
| `focus-ring` | <#hex> | <#hex> | Anel de foco de teclado |
| `disabled` | <#hex> | <#hex> | Controle desabilitado |

- Dark mode: <PREENCHER: sim | não. Se sim, tokens semânticos trocam por tema; mesma hierarquia nos dois modos>
- Contraste: texto >= 4,5:1 (3:1 para texto grande e ícones de UI) contra o fundo, nos dois modos. Cor nunca é o único sinal de estado (acompanhar de ícone ou texto).
- Dados/gráficos: <PREENCHER: paleta categórica, sequencial e divergente, ou N/A>

### 3.2 Tipografia
- Display/heading: <PREENCHER> · Corpo: <PREENCHER> · Mono: <PREENCHER>
- Carregamento: <PREENCHER: fonte do sistema | self-host | Google Fonts, com fallback>

| Estilo | Tamanho / linha | Peso | Uso |
|---|---|---|---|
| `display` | <PREENCHER> | <PREENCHER> | Hero, números grandes |
| `h1` | <PREENCHER> | <PREENCHER> | Título de página |
| `h2` | <PREENCHER> | <PREENCHER> | Seção |
| `h3` | <PREENCHER> | <PREENCHER> | Subseção, título de cartão |
| `body` | <PREENCHER> | <PREENCHER> | Texto corrido |
| `body-sm` | <PREENCHER> | <PREENCHER> | Apoio, tabelas |
| `caption` | <PREENCHER> | <PREENCHER> | Legendas, metadados |
| `code` | <PREENCHER> | <PREENCHER> | Trechos e valores técnicos |

- Medida de linha: 45-75 caracteres no texto corrido. Tracking e pesos: <PREENCHER>.

### 3.3 Espaçamento e layout
- Grid base: <PREENCHER: 4 px | 8 px>. Escala: <PREENCHER: ex.: 4, 8, 12, 16, 24, 32, 48, 64>. Sem número mágico fora da escala.
- Container máximo: <PREENCHER> · Colunas: <PREENCHER> · Gutter: <PREENCHER>
- Breakpoints: <PREENCHER: ex.: sm 640, md 768, lg 1024, xl 1280>. Abordagem: <mobile-first | desktop-first>.
- Densidade: <compacta | confortável>. Alvo de toque mínimo: 44 x 44 pt (mobile).

### 3.4 Forma e elevação
- Raio: <PREENCHER: ex.: sm 4, md 8, lg 12, full> · Borda: <PREENCHER: largura>
- Sombra/elevação: <PREENCHER: níveis 0-3, ou nenhuma>
- Z-index: <PREENCHER: escala nomeada — dropdown, sticky, modal, toast>

### 3.5 Movimento
- Durações: <PREENCHER: ex.: rápida 120 ms, base 200 ms, lenta 320 ms> · Easing: <PREENCHER>
- Movimento só comunica mudança de estado ou relação espacial. Respeitar `prefers-reduced-motion` (ou "Reduzir movimento" no SO).

### 3.6 Iconografia e imagem
- Biblioteca de ícones: <PREENCHER: ex.: lucide, SF Symbols> · Tamanhos: <PREENCHER> · Traço: <PREENCHER>
- Imagens/ilustração: <PREENCHER: estilo, proporções, tratamento, texto alternativo obrigatório>

## 4. Componentes

Todo componente documenta: anatomia, variantes, tamanhos, estados e comportamento. Estados obrigatórios: padrão, hover, foco visível, ativo/pressionado, desabilitado, carregando, erro, vazio (quando faz sentido).

| Componente | Variantes | Tamanhos | Estados cobertos | Código | Teste |
|---|---|---|---|---|---|
| Botão | primary, secondary, ghost, destructive | sm, md, lg | todos | <PREENCHER: caminho> | componente + visual |
| Campo de texto | padrão, com ícone, com ajuda | md | padrão, foco, erro, desabilitado | | componente + a11y |
| Seleção (select, checkbox, radio, switch) | checkbox (lista de Ajustes), picker de time (Ajustes), barra de abas própria (abas do popover, cada aba divide a largura igualmente) | | padrão, foco, desabilitado, vazio ("nada marcado"), carregando, erro | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + a11y |
| Campo de busca | com ícone de lupa, texto de apoio por aba | md | padrão, foco, sem resultado | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + a11y |
| Linha expansível (D06) | recolhida, expandida (fundo de destaque; área com resumo, barra, etapas e botão Abrir) | | padrão, expandida, foco, carregando ("Carregando checks…"), erro ("Não deu para buscar os checks."), vazio ("Nenhum check neste commit.") | `DevDeck/Views/PopoverLines.swift`, `DevDeck/Views/LineDetailViews.swift` | componente + E2E/a11y |
| Linha de workflow (D08) | execução rodando (glifo play.fill) e na fila/esperando (glifo clock), ambas com selo roxo, título do workflow, subtítulo "repositório · branch · evento" (+ rótulo da conta com 2+ contas) e tempo à direita ("2 min" ou "na fila") | | padrão, foco, vazio ("Nenhum workflow em andamento."), nada marcado ("Nenhum repositório marcado. Escolha em Ajustes."), carregando ("Consultando…"), erro (bloco com Abrir Ajustes e Tentar de novo), erro parcial (aviso vermelho por repositório acima da lista), sem resultado | `DevDeck/Views/PopoverLines.swift` (`WorkflowLineView`), `DevDeck/Views/PopoverViewModel+Workflows.swift` | unitário (view model) + previews + revisão de prints |
| Link | | | | | |
| Cartão / painel | | | | | |
| Tabela / lista | lista do popover com altura do conteúdo até o que cabe na tela; checkboxes de Ajustes com mínimo de 180 pt, sem altura fixa; lista de organizações sem rolagem (altura das linhas) | | vazio, carregando, erro, sem resultado, nada marcado | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + E2E/a11y |
| Lista de contas (seleção de conta, D07) | linha com avatar (círculo), nome (login ou rótulo), subtítulo "rótulo · token" (GitHub: "rótulo · token classic") e estado do token; selecionada com fundo de destaque | | padrão, selecionada, token salvo ("✓ token salvo", prototipado); token inválido ("token inválido", em vermelho), sem token, token não salvo e vazio (sem conta) são da implementação, não prototipados | `DevDeck/Views/SettingsAccounts.swift` | componente + a11y |
| Navegação (barra, abas, breadcrumb) | abas do popover, barra própria de largura total em `DevDeck/Views/PopoverHeader.swift` (Vercel N / GitHub N / Workflows N / EAS N / Servidores N, com N = fora do ar, popover de 440 pt; o contador de Workflows só aparece depois da primeira busca) e abas de Ajustes (Geral, GitHub, Vercel, EAS, Servidores) | | ativo | `DevDeck/Views/MenuBarView.swift`, `DevDeck/Views/SettingsView.swift` | componente + E2E |
| Modal / diálogo / popover | | | | | |
| Toast / alerta / banner | | | | | |
| Avatar / selo / tag | | | | | |
| <PREENCHER: componentes específicos do produto> | | | | | |

Por componente, registrar em `design/components.md` (ou Storybook) a anatomia e a regra de uso; o que não tiver variante documentada não existe.

## 5. Padrões de interface
- Linha expansível (popover, D06): toque expande ou recolhe; uma linha expandida por vez, nas duas abas. Barra de etapas com cores do estado (verde ok, laranja rodando, vermelho falha, cinza pendente) e sempre com glifo e texto ao lado (cor nunca sozinha). Expandida mostra o botão "Abrir". Sem chamada extra para linha recolhida.
- Formulários: rótulo sempre visível, validação ao sair do campo, mensagem de erro ao lado do campo e acionável, foco vai para o primeiro erro.
- Feedback: <PREENCHER: quando usar toast, banner, inline, modal>. Ação destrutiva pede confirmação ou desfazer.
- Carregamento: <PREENCHER: skeleton | spinner | barra, e a partir de quantos ms>
- Contas (Ajustes, D07): a lista de contas fica no topo de cada aba de serviço. Adicionar e remover mexem no rascunho e só valem no Salvar; remover pede confirmação ("Remover conta?"). O token nunca volta para o campo: depois de salvo, o campo fica vazio e a lista mostra o estado. Rótulo livre por conta, com "Pessoal" como padrão da conta migrada.
- Estado vazio: explica o que é a área e oferece a próxima ação.
- Estado de erro: diz o que houve, o que fazer e permite tentar de novo. Quando a causa é permissão (SSO ou política da organização), não manda tentar de novo: diz que o token não tem acesso e que é preciso autorizá-lo na organização ou gerar outro. Falha de uma parte (uma organização) vira aviso acima da lista, sem apagar o resto.
- Navegação: <PREENCHER: estrutura, profundidade máxima, onde fica a ação principal>
- Tabelas e listas: <PREENCHER: ordenação, paginação, busca, seleção em massa>
- Responsividade: <PREENCHER: o que reflui, o que esconde, o que vira outro componente>

## 6. Acessibilidade
- Meta: WCAG 2.2 AA.
- Navegação completa por teclado, ordem de foco lógica, foco sempre visível.
- Semântica correta (landmarks, headings em ordem, rótulos, `aria-*` só onde o HTML nativo não resolve). Em app nativo: rótulos de acessibilidade e Dynamic Type.
- Alvos de toque e clique com tamanho mínimo; texto redimensionável até 200% sem perda.
- Verificação: axe-core no CI nos componentes e telas, mais passada manual de teclado e leitor de tela antes de release (ver `docs/TESTING.md`).

## 7. Conteúdo e microcopy
- Idioma da UI: <PREENCHER: pt-BR> · Tratamento: <PREENCHER: você, informal | formal> · Tom: <PREENCHER>
- Mensagens: curtas, no ativo, sem culpar o usuário; erro diz causa e próximo passo.
- Formatos: datas <PREENCHER>, moeda <PREENCHER>, números <PREENCHER>. Capitalização de botões e títulos: <PREENCHER>.
- Internacionalização: <PREENCHER: só pt-BR | idiomas previstos e onde vivem as strings>

## 8. Regras (anti "AI slop")
- Sem degradê arco-íris, emoji decorativo ou glassmorphism sem propósito.
- Sem cartão dentro de cartão, sem sombra em tudo, sem ícone genérico para preencher espaço.
- Um único primário por tela; hierarquia clara entre primário, secundário e terciário.
- Espaçamento consistente com a escala; sem números mágicos.
- <PREENCHER: outras regras específicas do projeto>

## Fluxo de protótipo e aprovação

Nenhuma tela é desenvolvida sem protótipo aprovado. O inventário e o status de cada tela ficam em [design/telas.md](design/telas.md); o passo a passo em [design/README.md](design/README.md).

1. Definir a tela a partir de uma história do `docs/PRD.md`.
2. Prototipar usando só tokens e componentes deste arquivo. Ferramenta: Figma (Team PUCPR).
3. Cobrir os estados (padrão, vazio, carregando, erro) e os breakpoints/plataformas do projeto.
4. Lucas revisa e aprova; a data e o link entram em `design/telas.md`.
5. Só então implementar. A implementação é comparada com o protótipo (captura em `design/screenshots/`) e o teste visual/E2E da tela referencia o aprovado.
6. Componente ou token novo exigido pela tela entra neste arquivo antes (ou junto) e passa pela mesma aprovação.

## Referências visuais
- <PREENCHER: links/prints de telas que representam o alvo>

## Histórico
- AAAA-MM-DD: criação do design system.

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

# Inventário de telas — DevDeck

Fluxo e regras em [README.md](README.md). Tela só vai para desenvolvimento com status `aprovada`.

| ID | Tela / fluxo | História (PRD) | Estados prototipados | Protótipo | Status | Aprovada em | Notas |
|---|---|---|---|---|---|---|---|
| B00 | Identidade visual: logo ou ícone, paleta e tipografia ([`DESIGN.md`](../DESIGN.md) §1 e `brand/`) | todas | ícone do app (ícone A, pilha de cards), glifo da menu bar em 3 estados | [Figma, página Brand](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf?node-id=23-206) | implementada | 2026-12-01 | paleta e tipografia nativas Apple (sem cor de marca); ícone A escolhido entre 3 propostas (B deploy e C monograma descartadas); o app já tinha telas aprovadas antes desta regra |
| D01 | Popover padrão (ícone verde) | US-01, US-02, US-03 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D02 | Popover com falha e erro do GitHub (ícone vermelho) | US-01, US-02, US-03 | erro | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D03 | Popover sem tokens (ícone cinza) | US-01 | vazio | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D04 | Ajustes | US-05 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D05 | Notificação de deploy com falha | US-04 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D01 v2 | Popover com abas Vercel e GitHub, contagens, busca e lista rolável | US-02, US-03 | padrão, vazio, nada marcado, sem resultado, erro | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | implementada | 2026-12-01 | substitui D01-D04 (versão anterior do popover) |
| D04 v2 | Ajustes em abas Geral, GitHub e Vercel, com seletor de time e listas marcáveis | US-05 | padrão, carregando, erro, nada marcado | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | implementada | 2026-12-01 | substitui D01-D04 (versão anterior dos Ajustes); tudo desmarcado por padrão; aba GitHub substituída pela D04 v3 |
| D04 v3 | Ajustes, aba GitHub com seção de organizações (todos os PRs abertos) acima dos repositórios | US-03, US-05 | padrão | [Figma node 13:248](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf?node-id=13-248) | implementada | 2026-12-01 | substitui a aba GitHub do D04 v2 |
| D07 | Ajustes, aba GitHub e aba Vercel com várias contas: lista de contas, token e rótulo da conta selecionada, organizações e repositórios (ou time e projetos) dela | US-05 | padrão, token salvo | [Figma node 18:206](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf?node-id=18-206) | implementada | 2026-12-01 | o mesmo padrão vale para GitHub e Vercel; divergências do protótipo listadas abaixo |
| D06 | Popover com linha expandida: estágios do build (Vercel) e checks do PR (GitHub) | US-02, US-03, US-06 | expandida com build em andamento (Vercel), expandida com checks rodando (GitHub) | [Figma node 16:158](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf?node-id=16-158) (Vercel) e [node 16:286](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf?node-id=16-286) (GitHub) | implementada | 2026-12-01 | clique na linha expande ou recolhe (uma por vez, nas duas abas); botão "Abrir" dentro da área expandida |

Estados: padrão, vazio, carregando, erro (marcar os que se aplicam e foram prototipados).
Status: rascunho, em revisão, aprovada, implementada.

## Fluxos

| Fluxo | Telas | Protótipo navegável | Status |
|---|---|---|---|
| Primeiro uso até ver dados | D03, D04, D01 | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada |
| Deploy falha | D05, D02 | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada |

Notas: Ajustes ganhou o toggle "Notificar quando um deploy falhar" (aprovado junto). Estado nunca só por cor: glifo e texto acompanham.

Ícone da menu bar (aprovado em 2026-12-01, D01 a D03): a bolinha colorida com "DD" virou um glifo por estado, `checkmark.circle.fill` verde, `exclamationmark.triangle.fill` vermelho e `questionmark.circle` cinza (template, acompanha a menu bar). Verde e vermelho usam imagem não-template porque a label do `MenuBarExtra` é desenhada como template e perderia a cor.

Popover (implementação de #16/#17, 2026-12-01): ícones de estado em SF Symbols (mesma decisão do ícone da menu bar); repositório como `owner/repo`; rodapé "Atualizado agora" abaixo de 60 s e "Última consulta" quando há falha; textos de vazio e erro que não estavam no protótipo ("Nenhum deploy recente.", "Nenhum PR aberto.", "Token da Vercel não configurado."); carregamento só desabilita "Recarregar", sem skeleton. Status do CI na linha de PR ficou para https://github.com/LucasStop/devdeck/issues/29.

Ajustes (implementação de #19, 2026-12-01; regras de seleção superadas pela v2 abaixo): "✓ válido" virou "✓ salvo" (não há chamada de validação do token); "••••••••" é só placeholder quando já existe token salvo, nunca o valor; intervalo em Stepper de 15 a 3600 s; o último projeto marcado não pode ser desmarcado; estados de carregando e erro da lista de projetos e o aviso "Salve o token da Vercel..." foram acrescentados; Salvar e Cancelar fecham a janela.

Versão 2 (issue #32, aprovada em 2026-12-01; substitui D01-D04): popover com abas Vercel e GitHub, cada uma com contagem no rótulo; busca só da aba ativa (projeto ou branch na Vercel, título ou repositório no GitHub); lista rolável de altura máxima fixa com rodapé sempre visível. Aba sem nada marcado mostra "Nenhum projeto marcado. Escolha em Ajustes." ou "Nenhum repositório marcado. Escolha em Ajustes." e não conta para o ícone. Ajustes em três abas (Geral, GitHub, Vercel): token com link de criação, seletor de time Vercel (ou "Pessoal"), lista de projetos e de repositórios com busca e "N de M marcados". Tudo começa desmarcado; não há regra de "vazio = todos" nem de "último não pode ser desmarcado". Ícone vermelho só quando o deploy mais recente de um projeto marcado falhou.

Divergências do protótipo na implementação v2: o resumo "N seus · N revisões" e os cabeçalhos de seção do popover não estão no protótipo e foram removidos; Salvar e Cancelar ficam juntos no rodapé da janela de Ajustes (o protótipo mostra por aba), com o mesmo efeito.
- 2026-12-01: "Marcar todos" e "Desmarcar todos" acima das listas de D04 v2 (pedido do Lucas), atuando só sobre o resultado da busca.

Versão 3 (issue #37, aprovada em 2026-12-01; substitui a aba GitHub do D04 v2): seção "Organizações (todos os PRs abertos)" acima de "Repositórios monitorados", sem busca, com "N de M marcadas" e a ajuda do token classic (escopos repo e read:org; o fine-grained só enxerga um owner por token). Organização marcada soma todos os PRs abertos dela aos repositórios marcados, sem duplicar. Divergências do protótipo na implementação: texto "Nenhuma organização nesta conta." (conta sem org) e aviso de erro da listagem na própria seção não estão no protótipo; a lista de organizações não tem rolagem própria (altura pelo conteúdo, como no protótipo), e a lista de repositórios cresce com a janela (mínimo 180 pt).

Linha expandida (issue #39, aprovada em 2026-12-01 como D06; substitui o rascunho da #29): Vercel mostra o estado e o tempo no estado, a média dos deploys prontos já carregados, uma barra proporcional e as etapas (Na fila, Build, Pronto ou Falhou; com log lido: Clonando e instalando, Build, Deploy, Verificações). GitHub mostra os check runs do head do PR com "Checks: N de M" e o tempo, e o status combinado ("CI rodando", "CI verde", "CI falhou"). Divergências do protótipo na implementação: (1) o status combinado aparece só na linha expandida, porque na linha recolhida exigiria uma chamada por PR, e o pedido é não multiplicar chamadas; o protótipo mostra na recolhida. (2) Botão "Abrir" na área expandida, que não está no protótipo (ajuste aprovado pelo Lucas). (3) Etapa final (Pronto/Falhou) não mostra duração. (4) Linha expandida ganha fundo de destaque. (5) Etapas finas só aparecem quando o log do build é lido (deploy em andamento ou com falha); fora disso vale só a etapa Build. (6) Textos novos fora do protótipo: "Carregando checks…", "Não deu para buscar os checks.", "Nenhum check neste commit.", "Na fila há", "Falhou após".

Layout (issue #36, 2026-12-01, sem mudança de conteúdo no protótipo): popover com a lista na altura do conteúdo, até 360 pt, e avisos e vazio também na altura natural; Ajustes abre em 560 x 720, redimensionável, com mínimo de 520 x 520.

Contas (issue #40, D07, aprovada em 2026-12-01 para GitHub e Vercel): cada aba de Ajustes começa pela seção "Contas (tokens ficam só no Keychain)", com lista selecionável, "＋ Adicionar conta" e "− Remover" (com confirmação). Abaixo, o token e as seleções da conta marcada. Organizações e repositórios (ou time e projetos) são da conta selecionada, com cabeçalhos "Organizações de <login>", "Repositórios de <login>" e "Projetos de <login>". Adicionar e remover valem só ao clicar em Salvar; cancelar descarta. Na fila do popover, com duas ou mais contas no mesmo serviço, cada linha mostra o rótulo da conta de origem, e erro de uma conta vira aviso acima da lista sem apagar as outras.

Divergências do protótipo na implementação: (1) campo "Rótulo" acrescentado, porque o rótulo livre é exigido pela issue e o protótipo não tem campo para ele (decisão do Lucas em 2026-12-01: o campo fica); (2) subtítulo da conta na Vercel é "rótulo · token" (sem "classic", que só vale para o GitHub); (3) "token inválido" aparece para qualquer falha de validação do login, inclusive rede, como a issue pede; (4) confirmação ao remover conta e os estados de linha "token não salvo", "sem token" e "token inválido", que o protótipo não mostra (o protótipo mostra só "✓ token salvo"); (5) textos de vazio "Adicione uma conta do GitHub para escolher repositórios e organizações." e "Adicione uma conta da Vercel para escolher o time e os projetos.", quando não há conta do serviço.
- 2026-12-01 (#42): lista do popover usa ViewThatFits (sem scroll até 360 pt, com scroll acima); a medição por PreferenceKey ficava em 0 e escondia a lista.
- 2026-12-01 (#45): sem medir altura; até 8 linhas (linha expandida conta 4 a mais) a lista não rola e fica na altura natural, acima disso ScrollView de 360 pt.
- 2026-12-01 (#47): popover atualiza ao abrir e a cada 15 s enquanto aberto; contadores Vercel e GitHub mudam juntos (o ciclo de fundo segue no intervalo dos Ajustes).
- 2026-12-01 (#52): IDV aplicada (B00): ícone A (pilha de cards) em `design/brand/` e no `AppIcon.appiconset`; DESIGN.md §1 preenchido.

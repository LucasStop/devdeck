# Inventário de telas — DevDeck

Fluxo e regras em [README.md](README.md). Tela só vai para desenvolvimento com status `aprovada`.

| ID | Tela / fluxo | História (PRD) | Estados prototipados | Protótipo | Status | Aprovada em | Notas |
|---|---|---|---|---|---|---|---|
| D01 | Popover padrão (ícone verde) | US-01, US-02, US-03 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D02 | Popover com falha e erro do GitHub (ícone vermelho) | US-01, US-02, US-03 | erro | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D03 | Popover sem tokens (ícone cinza) | US-01 | vazio | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D04 | Ajustes | US-05 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |
| D05 | Notificação de deploy com falha | US-04 | padrão | [Figma](https://www.figma.com/design/2ESdZrdD6wRQttL7weEYEf) | aprovada | 2026-12-01 | |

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

Ajustes (implementação de #19, 2026-12-01): "✓ válido" virou "✓ salvo" (não há chamada de validação do token); "••••••••" é só placeholder quando já existe token salvo, nunca o valor; intervalo em Stepper de 15 a 3600 s; o último projeto marcado não pode ser desmarcado; estados de carregando e erro da lista de projetos e o aviso "Salve o token da Vercel..." foram acrescentados; Salvar e Cancelar fecham a janela.

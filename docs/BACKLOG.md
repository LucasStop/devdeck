# Backlog — DevDeck

Fonte das issues iniciais. `~/.claude/templates/criar-issues.sh` lê este arquivo e cria uma issue por bloco `## `. Depois de criadas, a issue no GitHub é a fonte; este arquivo vira histórico.

Formato do bloco: `## título`, linhas de metadado (`id:` nome curto, `labels: a, b`, `pai: id` vira sub-issue do pai, `depende: id1, id2` vira "bloqueada por"), corpo em Markdown. Id que não existe (bloco removido no perfil) é ignorado. Uma issue por história do [PRD](PRD.md) (título `US-01: ...`, critério de aceite copiado) mais as de fundação abaixo. Issue grande demais para um PR vira duas.

Status: rascunho. Aprovado em AAAA-MM-DD <!-- trocar a data quando o Lucas aprovar a lista -->

## epic: Fundação
id: fundacao
labels: epic

Base do projeto antes de qualquer feature: esteira, estratégia de testes, arquitetura, design system, protótipos e contratos. Sub-issues abaixo.

## epic: MVP
id: mvp
labels: epic
depende: fundacao

Histórias do PRD. Cada sub-issue é uma história com critério de aceite.

## chore(ci): esteira de CI e lefthook rodando
id: ci
labels: fundacao
pai: fundacao

Rodar cada passo do CI localmente, `lefthook install`, ligar o CI no GitHub e marcar como obrigatório no ruleset. Ver `~/.claude/templates/esteira/README.md`.

Aceite: PR de teste passa no CI; commit com segredo é barrado pelo hook.

## docs(testing): estratégia de testes aprovada
id: testing
labels: fundacao
pai: fundacao

Revisar `docs/TESTING.md` (matriz do perfil), ajustar por risco e registrar `aprovada em AAAA-MM-DD`.

Aceite: `docs/TESTING.md` sem marcador de pendência e com aprovação datada.

## docs(architecture): arquitetura e partes aprovadas
id: architecture
labels: fundacao
pai: fundacao

Fechar `docs/ARCHITECTURE.md` (partes, fluxos, riscos) e registrar `aprovada em AAAA-MM-DD`.

Aceite: `docs/ARCHITECTURE.md` sem marcador de pendência e com aprovação datada.

## docs(design): design system aprovado
id: design
labels: fundacao, design
pai: fundacao
depende: architecture

Preencher `DESIGN.md` (tokens, tipografia, componentes, acessibilidade, microcopy) e registrar aprovação.

Aceite: `DESIGN.md` sem marcador de pendência e com aprovação datada.

## docs(design): prototipar e aprovar as telas
id: telas
labels: fundacao, design
pai: fundacao
depende: design

Um protótipo por tela do inventário em `design/telas.md`, usando os tokens do `DESIGN.md`. Tela só vira issue de implementação depois de aprovada.

Aceite: toda tela do MVP com protótipo e data de aprovação em `design/telas.md`.


## US-01: <PREENCHER título da história>
id: us-01
labels: feature
pai: mvp
depende: ci, testing, architecture, telas, api

<PREENCHER: copiar a história e o critério de aceite do PRD. Uma issue por história; ajustar `depende:` (outras histórias ou só o que ela precisa).>

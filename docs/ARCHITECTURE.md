# Arquitetura — DevDeck

Visão das partes do sistema e de como se conectam. Cada parte aqui ganha uma linha em [TESTING.md](TESTING.md). Decisões difíceis de reverter viram ADR em [adr/](adr/).
Parte com UI tem suas telas em [../design/telas.md](../design/telas.md).

Status: <PREENCHER: rascunho | aprovada em AAAA-MM-DD>

## 1. Contexto
- O que o sistema faz: <PREENCHER: 2-3 linhas, ligando ao PRD>
- Quem usa e quem integra: <PREENCHER: usuários, sistemas externos>
- Restrições: <PREENCHER: prazo, custo, plataforma, LGPD, offline, desempenho>

## 2. Partes do sistema

Inventário. Marcar `-` quando a parte não existe.

| Parte | Responsabilidade | Tecnologia | Dono / pasta | Depende de | Dado sensível? |
|---|---|---|---|---|---|
| Interface (web / mobile / nativo) | <PREENCHER> | <PREENCHER> | <PREENCHER> | API | |
| API / backend | | | | Domínio, Persistência | |
| Domínio / regras de negócio | | | | | |
| Persistência (banco, cache, arquivos) | | | | | |
| Autenticação e permissões | | | | | |
| Integrações externas | | | | | |
| Jobs, filas, agendamentos | | | | | |
| CLI / automações | | | | | |
| Dados / ETL / ML | | | | | |
| Infra, deploy e observabilidade | | | | | |

## 3. Diagrama

```mermaid
flowchart LR
  U[Usuário] --> UI[Interface]
  UI --> API[API]
  API --> D[Domínio]
  D --> DB[(Banco)]
  API --> EXT[Integração externa]
```

<PREENCHER: ajustar às partes reais.>

## 4. Fluxos principais
- <PREENCHER: fluxo 1, passo a passo entre as partes (liga a uma história do PRD)>

## 5. Dados
- Entidades principais e relações: <PREENCHER: ou link para schema/ERD>
- Retenção, backup e migração: <PREENCHER>

## 6. Segurança e privacidade
- Autenticação / autorização: <PREENCHER>
- Segredos: variáveis de ambiente, nunca no repositório. Lista em `.env.example`.
- Dados pessoais e LGPD: <PREENCHER>

## 7. Ambientes e deploy
- Ambientes: <PREENCHER: local, preview por PR, produção>
- Portas locais: painel `3000`, site `3001` (regra global).
- Deploy: <PREENCHER>; rollback: <PREENCHER>.

## 8. Qualidade e operação
- Estratégia de testes: [TESTING.md](TESTING.md).
- Observabilidade (logs, métricas, alertas): <PREENCHER>
- Requisitos não funcionais com meta: <PREENCHER: desempenho, disponibilidade, acessibilidade>

## 9. Riscos e dívida conhecida
- <PREENCHER: risco, impacto, mitigação>

## 10. Decisões (ADR)

| ADR | Decisão | Status |
|---|---|---|
| [0001](adr/0001-exemplo.md) | <PREENCHER> | proposta |

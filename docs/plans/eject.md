# Saída do Hidra (`mix hidra.eject`) — pendente

## Resumo

- **Status:** pendente, registrado em 2026-12-16. Nada implementado.
- **Objetivo:** o Hidra continua como biblioteca, mas todo projeto tem uma saída pronta: um comando
  que leva para dentro do projeto o código que hoje vem dos pacotes, e o projeto passa a não
  depender do Hidra (risco de o Hidra deixar de ser mantido).
- **Decidido:** o lint e o check vão copiados para o projeto (não ficam como dependência de dev);
  o Hidra continua igual para quem não sair; scripts para a parte mecânica, guia para a IA só no
  que exige julgamento.
- **Próximo passo:** quando retomado, abrir a branch `eject` e seguir as etapas abaixo, com commit
  por etapa; o `main` só muda com merge aprovado.

Detalhes abaixo só para quem vai executar.

## O que sai do pacote e vai para o projeto

| Hoje (pacote) | Depois do eject |
|---|---|
| Contas (`Hidra.Account.*`, `Hidra.Access.*`: sessão, token, `LiveAuth`, validações) | módulos `MeuApp.Accounts.*`/`MeuApp.Access.*` do projeto |
| Bloco `permissions` (rbac, policies geradas na compilação) | `policies do ... end` por extenso em cada resource, geradas a partir do mesmo transformer, e o check de permissão (`MeuApp.Access.Checks.Can`) no projeto |
| `use Hidra.Resource` e `Hidra.Domain` | `use Ash.Resource`/`Ash.Domain` com a configuração explícita |
| Admin (`hidra_admin`) | LiveViews copiadas para `lib/meu_app_web/admin/` |
| CORS, plug de token, `Hidra.Rpc`, rate limit, tenant | módulos do projeto |
| Checks do Credo (13) e etapas do `hidra.check` | `credo/checks/` e uma task `mix check` do projeto |
| Verifiers das DSLs (`rbac/*`, `api/*`, `accounts/*`, maioria de `tenant/*`, `ratelimit/*`) | somem com as DSLs (o código passa a ser explícito) |
| Boundary | continua (biblioteca própria) |

O banco não muda: tabelas e migrações já são do projeto.

## Etapas

1. Lint e check copiados (`credo/checks/`, `mix check`), passando num projeto gerado sem o Hidra.
2. `permissions` → policies explícitas, com teste que compara as policies antes e depois
   (`Ash.Policy.Info.policies/1`).
3. Accounts e access para o namespace do projeto.
4. Admin, CORS, RPC, rate limit, tenant, storage.
5. Guia para a IA na skill (`skills/hidra/references/sair-do-hidra.md`) e cenário com Docker:
   gerar com todos os módulos, `mix hidra.eject`, remover o Hidra, e o projeto compila, passa nos
   testes e no `mix check`, e login e permissões funcionam igual.

O `mix hidra.eject` termina em JSON com o que converteu e a lista do que não conseguiu converter
sozinho (código escrito à mão usando helpers do Hidra, policies customizadas).

## Custos conhecidos

- Correções do Hidra deixam de chegar ao projeto que saiu.
- Mais código no projeto (policies por extenso).
- O eject acompanha o Hidra: o cenário com Docker quebra quando um módulo muda sem ele.

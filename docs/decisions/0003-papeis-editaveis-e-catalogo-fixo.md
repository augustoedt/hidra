# ADR 0003 — Papéis editáveis no banco, catálogo de permissões fixo no código

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

O framework vai servir sistemas diferentes. Papéis fixos no código (como na biblioteca
`ash_rbac`, que gera policies por nome de papel) exigem editar cada resource e fazer deploy para
criar um papel. Grants por usuário não permitem revogar o acesso de um grupo de uma vez.

## Decisão

- As permissões são um catálogo fechado no código (`Ash.Type.Enum`). Uma action nova exige uma
  permissão nova, que entra por código e revisão.
- Os papéis são registros no banco, editáveis por quem tem `roles_manage`, separados por realm.
  Os papéis built-in vêm de seed e não podem ser editados nem excluídos.
- Cada conta tem um papel. O escopo (tenant, organizações) fica numa dimensão separada.
- As policies perguntam pela permissão, nunca pelo papel.

## Consequências

- Criar um papel não exige deploy; criar uma permissão exige.
- O papel precisa ser carregado no ator em cada fronteira de autorização (requisição, evento LiveView).
- A tela de papéis é obrigatória em todo projeto com mais de um papel editável.

## Como verificar

Verifiers `KnownPermission`, `EveryActionCovered` e `NoRoleCheck`, mais os testes gerados de
escalada e revogação ([02](../spec/02-rbac.md)).

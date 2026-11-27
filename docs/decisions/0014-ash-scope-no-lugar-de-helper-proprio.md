# ADR 0014 — `Ash.Scope` no lugar de um helper próprio para ator e tenant

- **Data:** 2026-11-27
- **Status:** aceita (especificação)

## Contexto

A spec previa um helper próprio, `Hidra.Tenancy.current(conn_ou_socket)`, e uma regra Credo
para a web nunca esquecer o ator nem tirar o tenant de um parâmetro. O Ash já tem isso:
`Ash.Scope` junta ator, tenant e contexto num struct que as code interfaces aceitam como
`scope:` (`ash/lib/ash/scope.ex`, guia de multitenancy). Pelo [ADR 0011](0011-documentacao-do-ash-como-fonte.md),
o que o Ash resolve o Hidra usa.

## Decisão

- O `hidra.install` gera `MeuApp.Scope`, um struct com `current_user` (com o papel carregado) e,
  com tenancy, `current_tenant`, implementando `Ash.Scope.ToOpts`.
- O `Hidra.Access.Plug` e o `on_mount :load_role` montam o scope e o deixam em `current_scope`.
  Com tenancy, o tenant entra no mesmo scope (fase 2b); nenhuma chamada da web muda.
- A web chama as code interfaces com `scope: current_scope`. O tenant da web só vem do scope.
- O scope nunca carrega `authorize?: false`. A regra `ash/no-authorize-false-in-web` passa a
  cobrir também o `ToOpts` do scope, porque ele seria um jeito de desligar a autorização sem
  aparecer na chamada.
- O helper `Hidra.Tenancy.current/1` sai da spec.

## Consequências

- Uma chamada da web passa a ter um argumento só para ator e tenant, e o agente não tem como
  esquecer um dos dois.
- A tenancy (fase 2b) entra sem reescrever as chamadas feitas na fase 3.

## Como verificar

- O teste do `hidra.install` confere que `MeuApp.Scope` implementa `Ash.Scope.ToOpts` e que o
  plug e o on_mount deixam `current_scope` com o papel carregado.
- Um `ToOpts` que devolve `authorize?: false` faz o `hidra.check` falhar com
  `ash/no-authorize-false-in-web`.

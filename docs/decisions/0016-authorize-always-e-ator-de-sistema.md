# ADR 0016 — Todo domain com `authorize :always`; operações de sistema por um ator de sistema

- **Data:** 2026-11-27
- **Status:** aceita (especificação)

## Contexto

O Hidra barra `authorize?: false` em três lugares: no código da web (`ash/no-authorize-false-in-web`),
no `default_options` dos `define` (`api/no-authorize-false-default`) e no scope (ADR 0014). Cada
lugar novo por onde o flag pode entrar pede uma regra nova.

O Ash já resolve isso no domain: `authorization do authorize :always end` força `authorize?: true`
em toda chamada ao domain, e um `authorize?: false` passado por qualquer caminho deixa de ter efeito
(guia Actors & Authorization, seção Domain Authorization Configuration).

## Decisão

- Todo domain gerado pelo Hidra declara `authorization do authorize :always end`.
- Uma regra nova, `rbac/authorize-always`, verifier do `Hidra.Domain`, acusa domain sem essa
  configuração.
- Operações de sistema (seed, carregar o papel da sessão, jobs) não desligam a autorização: rodam
  com um ator de sistema, `Hidra.Access.system_actor/0`, cujo papel tem a permissão reservada
  `:system`.
- O bypass gerado no domain cobre as permissões reservadas (`internal_owner` e `system`). As duas
  nunca vão para papéis editáveis (`NoEscalation`).
- As regras contra `authorize?: false` continuam como segunda camada e como mensagem de erro que
  ensina o caminho certo.

## Consequências

- Nenhum código do projeto precisa de `authorize?: false`.
- Toda operação de sistema aparece com um ator identificado, o que vale também para a auditoria
  (PaperTrail).
- Falta confirmar, na etapa 5 da fase 3, que o AshAuthentication funciona com `authorize :always`.
  Em princípio, o bypass `AshAuthentication.Checks.AshAuthenticationInteraction` das policies do
  `User` cobre as chamadas internas dele. Se não cobrir, este ADR é revisto antes do instalador.

## Como verificar

- Um domain sem `authorize :always` faz o `hidra.check` falhar com `rbac/authorize-always`.
- Teste: uma chamada com `authorize?: false` a um domain gerado continua negada sem permissão.
- Teste: o seed roda com `system_actor/0` e cria os papéis built-in.

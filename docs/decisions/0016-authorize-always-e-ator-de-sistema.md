# ADR 0016 — Todo domain com `authorize :always`; operações de sistema por um ator de sistema

- **Data:** 2026-11-27
- **Status:** revista em 2026-11-27: o `authorize :always` saiu; o ator de sistema e o bypass ficaram

> **Vigente hoje:** ator de sistema (`Hidra.Access.system_actor/0`) e bypass das permissões
> reservadas em cada resource do bloco `permissions`. **Não vigente:** `authorize :always` em todo
> domain e a regra `rbac/authorize-always`. Motivo na seção "Revisão" abaixo.

## Contexto

O Hidra barra `authorize?: false` em três lugares: no código da web (`ash/no-authorize-false-in-web`),
no `default_options` dos `define` (`api/no-authorize-false-default`) e no scope (ADR 0014). Cada
lugar novo por onde o flag pode entrar pede uma regra nova.

O Ash já resolve isso no domain: `authorization do authorize :always end` força `authorize?: true`
em toda chamada ao domain (guia Actors & Authorization, seção Domain Authorization Configuration).
Na prática (Ash 3.38.1, conferido em teste), uma chamada com `authorize?: false` não é ignorada: levanta
`Ash.Error.Forbidden.DomainRequiresAuthorization`. O erro aparece na hora, por qualquer caminho.

## Decisão

- Todo domain gerado pelo Hidra declara `authorization do authorize :always end`.
- Uma regra nova, `rbac/authorize-always`, verifier do `Hidra.Domain`, acusa domain sem essa
  configuração.
- Operações de sistema (seed, carregar o papel da sessão, jobs) não desligam a autorização: rodam
  com um ator de sistema, `Hidra.Access.system_actor/0`, cujo papel tem a permissão reservada
  `:system`.
- O bypass das permissões reservadas (`internal_owner` e `system`) é gerado pelo transformer do
  bloco `permissions` em cada resource, como primeira policy, e não no domain: assim não depende de o
  domain ter o `Ash.Policy.Authorizer`. As duas permissões nunca vão para papéis editáveis
  (`NoEscalation`).
- As regras contra `authorize?: false` continuam como segunda camada e como mensagem de erro que
  ensina o caminho certo.

## Revisão (2026-11-27)

Ao implementar a etapa 3 da fase 3, o cálculo `profile` do `User` (ADR 0015) quebrou com
`DomainRequiresAuthorization`. O próprio Ash roda com `authorize?: false` as leituras das
dependências de um cálculo (`Ash.Resource.Calculation.LoadRelationship` herda o contexto do
cálculo, que por desenho não passa por autorização) e tem cerca de 30 chamadas internas com esse
flag. Com `authorize :always`, todas levantam erro: qualquer cálculo que carregue relacionamento
quebraria nos projetos gerados.

Decisão revista:

- sai a exigência de `authorize :always` e a regra `rbac/authorize-always`; os domains usam o padrão
  do Ash;
- ficam o ator de sistema e o bypass das permissões reservadas, que já resolvem seed, jobs e carga do
  papel sem `authorize?: false`;
- a proteção contra `authorize?: false` volta a ser das regras `ash/no-authorize-false-in-web`,
  `api/no-authorize-false-default` e da do scope (ADR 0014). O `authorize?: false` dentro de
  código do domain que o lint não alcança fica como limite conhecido.

## Consequências

- Nenhum código do projeto precisa de `authorize?: false`.
- Toda operação de sistema aparece com um ator identificado, o que vale também para a auditoria
  (PaperTrail).
- Falta confirmar, na etapa 5 da fase 3, que o AshAuthentication funciona com `authorize :always`.
  O risco é maior do que parecia: como `authorize?: false` levanta erro, qualquer chamada interna
  dele com esse flag quebra o login. O bypass `AshAuthentication.Checks.AshAuthenticationInteraction`
  cobre as chamadas autorizadas. Se houver chamada com `authorize?: false`, este ADR é revisto antes
  do instalador (por exemplo, `:always` só nos domains de produto).

## Desdobramento (2026-11-27)

O `Hidra.Access.can?/2` passou a tratar a permissão reservada como todas, para o dono não ser
barrado na web ([ADR 0018](0018-admin-liveview-acesso-e-componentes.md)).

## Como verificar

- Um domain sem `authorize :always` faz o `hidra.check` falhar com `rbac/authorize-always`.
- Teste: uma chamada com `authorize?: false` a um domain com `authorize :always` levanta
  `DomainRequiresAuthorization` (`test/hidra/dsl/permissions_test.exs`).
- Teste: o seed roda com `system_actor/0` e cria os papéis built-in.

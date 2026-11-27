# ADR 0001 — Igniter gera arquivos do projeto; Spark gera regras repetitivas

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

O framework precisa produzir dois tipos de código. Um não varia entre projetos e precisa ficar
sempre consistente, como a policy "action X exige permissão Y". O outro é do produto e vai ser
customizado: o catálogo de permissões, o resource `Role`, as telas.

Gerar tudo na compilação deixa o código do produto opaco e difícil de mudar. Gerar tudo como
arquivo faz o código repetitivo divergir com o tempo.

## Decisão

- **Extensões Spark** (transformers e verifiers) para o que é repetitivo e verificável: policies
  de permissão, atributos de atribuição de papel e as regras de API.
- **Geradores Igniter** para arquivos que passam a ser do projeto: resources, catálogo, telas,
  testes e configuração. São gerados uma vez e editados livremente.

Mesmo padrão do ecossistema Ash: `ash_authentication` acrescenta actions via DSL e gera
`User` e `Token` como arquivos pelo instalador.

## Consequências

- Mudança numa regra repetitiva chega a todos os projetos com um update de dependência.
- Mudança num arquivo gerado chega por `mix hidra.upgrade` (Igniter), com diff revisável.
- As policies geradas não aparecem no fonte. Para inspecionar:
  `Ash.Policy.Info.policies(Resource)` ou `mix ash.generate_policy_charts`.
- A ordem dos transformers é o ponto frágil em updates do Ash. Cada transformer tem um teste
  que compara as policies geradas com as esperadas.

## Como verificar

- Nenhum gerador escreve código que um transformer também gera.
- `mix test` do pacote `hidra` inclui o teste das policies geradas.

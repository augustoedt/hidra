# ADR 0008 — O admin é construído a partir de templates

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

O `--admin liveview | api` dizia onde o admin roda, mas não como ele é feito. Sem um template, cada
projeto (e cada agente) monta o shell, as tabelas e os formulários de um jeito, e a skill `phoenix-ash-admin-ui` depende de o
agente seguir passos à mão.

## Decisão

- Os dois modos de admin têm templates prontos: shell, páginas `index`, `show`, `form` e
  `destroy`, e as telas de papéis, contas e (com tenancy) tenants.
- O shell segue a referência da skill `phoenix-ash-admin-ui` (sidebar recolhível, header,
  tokens semânticos), igual nos dois modos.
- `mix hidra.gen.admin Domain.Resource` gera as páginas a partir das actions e do bloco
  `permissions` do resource, no modo configurado.
- Os templates podem ser sobrescritos pelo projeto com `hidra.gen.admin.eject`; a sobrescrita
  aparece no `hidra.info`.
- Não existe admin genérico em tempo de execução: o que é gerado vira código do projeto.

## Consequências

- O RBAC, a code interface e as regras `admin/*` valem para toda tela gerada desde o início.
- O modo `liveview` entra na fase 4 do roadmap; o modo `api`, na fase 5, junto com o front.
- A skill `phoenix-ash-admin-ui` passa a chamar `hidra.gen.admin` na fase 6.

## Como verificar

- O teste do pacote gera `--admin liveview` e `--admin api`, roda `hidra.gen.admin` num resource
  de exemplo e passa no `hidra.check`.
- Uma página do admin sem guarda de permissão faz o `hidra.check` falhar com `admin/route-guarded`.

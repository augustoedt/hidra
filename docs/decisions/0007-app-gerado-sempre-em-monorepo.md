# ADR 0007 — O app gerado é sempre um monorepo

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

Com backend e front em repositórios separados, toda mudança de contrato JSON:API exige uma
segunda mudança em outro repositório, e é fácil esquecer dela. Para
o agente de IA ([ADR 0005](0005-ia-como-usuario-principal.md)), ver só um lado significa mudar a
API sem saber o que quebra no front.

## Decisão

`mix hidra.new` gera sempre um único repositório:

```
meu_app/
├── AGENTS.md · README.md · docs/
├── docker-compose.yml
├── api/   Phoenix/Ash
└── web/   SvelteKit
```

Não há flag para repositórios separados. Um projeto sem front (`--front none`) continua sendo
um monorepo, só com `api/`, e pode ganhar `web/` depois com `mix hidra.gen.web`.

## Consequências

- Contrato (`api/priv/openapi.json`), SDK regenerado e ajuste nas páginas entram no mesmo commit.
- Um `AGENTS.md`, um `docs/` e um `hidra.check` cobrem o produto inteiro.
- O deploy continua por serviço: cada plataforma aponta para `api/` ou `web/` com filtro de
  caminho (no Railway, root directory e watch paths por serviço).
- Projetos já existentes em repositórios separados não são migrados pelo Hidra;
  só adotam as regras.

## Como verificar

- O teste de geração do `hidra.new` confere que existe um único `.git`, na raiz.
- `web/hidra.config.ts` aponta para `../api/priv/openapi.json`.

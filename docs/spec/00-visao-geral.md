# 00 — Visão geral

## Objetivo

Padronizar o desenvolvimento de aplicações fullstack com:

- **Backend:** Phoenix, Ash, AshPostgres, AshJsonApi, AshAuthentication, AshOban, AshPaperTrail.
- **Frontend:** SvelteKit (TypeScript, Tailwind, shadcn-svelte, Paraglide), consumindo o
  backend por um SDK gerado a partir do OpenAPI do AshJsonApi (hey-api + Zod).

O framework entrega três coisas:

1. **Geração:** uma CLI que cria o projeto e partes dele (resources, permissões) já no padrão.
2. **Runtime:** módulos prontos para o que se repete em todo projeto: RBAC, sessão, cliente da API.
3. **Verificação:** regras determinísticas (verifiers Spark, Credo, ESLint, CI) que falham quando o
   padrão é quebrado, com uma mensagem que diz como corrigir.

## Princípios

1. **Correção vira regra.** Sempre que alguém corrige um agente ou um humano, a pergunta é:
   "que regra ou que desenho de API torna esse erro impossível?". O catálogo em
   [05](05-lint-e-check.md) cresce só por esse caminho, e cada regra registra a correção que a originou.
2. **O desenho vem antes do lint.** Se a estrutura pode tornar o erro impossível, ela vence a
   regra. Exemplo: o SDK fica em `$lib/server/`, e o SvelteKit já proíbe esse import no cliente
   ([ADR 0004](../decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md)).
3. **A mensagem de erro ensina.** Toda regra diz o que está errado, por quê, como corrigir e qual
   documento explica ([formato](05-lint-e-check.md#formato-da-mensagem)).
4. **Na compilação o que não varia; uma vez o que é do produto.** Policies repetitivas vêm de uma
   extensão Spark. Resources, catálogo e telas são gerados uma vez pelo Igniter e passam a ser
   código do projeto ([ADR 0001](../decisions/0001-igniter-para-arquivos-spark-para-regras.md)).
5. **Documentação mora no código.** `@moduledoc` e `@doc` são a documentação. Comentário de
   "por quê" que pode virar teste ou regra vira teste ou regra
   ([ADR 0002](../decisions/0002-documentacao-no-codigo-e-regras-no-lugar-de-comentarios.md)).
6. **Nenhuma saída de emergência silenciosa.** Desativar uma regra exige uma referência a um ADR na própria linha.
7. **O agente de IA é usuário principal.** Comandos sem prompt, idempotentes, com saída JSON e
   documentação offline. Uma funcionalidade que o agente não consegue usar sozinho não entra
   ([06](06-uso-por-ia.md), [ADR 0005](../decisions/0005-ia-como-usuario-principal.md)).
8. **Gerador primeiro.** Código padronizável sai de um gerador determinístico; o modelo escolhe
   geradores e escreve só a lógica de negócio ([09](09-geradores.md), [ADR 0010](../decisions/0010-geradores-primeiro.md)).
9. **A documentação do Ash é a fonte.** Toda regra, gerador e template cita a página do Ash em que
   se apoia, na versão fixada ([mapa](../referencias/ash.md), [ADR 0011](../decisions/0011-documentacao-do-ash-como-fonte.md)).
10. **Extensão existente primeiro.** Módulos são extensões Ash; o Hidra adota as do ecossistema e
    só escreve as que faltam ([10](10-modulos.md), [ADR 0012](../decisions/0012-modulos-como-extensoes-ash.md)).

## Componentes

Repositório e distribuição decididos no [ADR 0009](../decisions/0009-repositorio-monorepo-e-distribuicao-via-git.md);
núcleo e módulos opcionais no [ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md).
Cada pacote é uma dependência via git; o projeto recebe o núcleo e os módulos escolhidos com `--with`.

```
hidra/                        (este repositório, monorepo)
├── elixir/hidra              núcleo (sempre instalado)
│   ├── Hidra.Domain              extensão de domain: regras de API e as de domain dos módulos
│   ├── Hidra.Credo.*             checks Credo (ash/*, docs/*, struct/*) e os dos módulos
│   ├── Hidra.Module, Modules     contrato de módulo e registro dos carregados
│   ├── Hidra.Gen.*               base dos geradores (Igniter)
│   ├── mix tasks                 hidra.install, hidra.check, hidra.explain, hidra.info, hidra.gen.*, hidra.plan, hidra.openapi, hidra.tidy
│   ├── módulos api e audit       hidra.openapi e etapa openapi do check; hidra.gen.audit
│   └── usage-rules.md + usage-rules/   regras para agentes, distribuídas pelo usage_rules
├── elixir/hidra_accounts     módulo accounts: Hidra.Dsl.Account, perfis por realm, hidra.accounts.install
├── elixir/hidra_rbac         módulo rbac: Hidra.Resource, Hidra.Dsl.Permissions, Hidra.Access, hidra.rbac.install, hidra.gen.permission
├── elixir/hidra_admin        módulo admin: templates LiveView, hidra.admin.install, hidra.gen.admin
├── elixir/hidra_tenant       módulo tenant: Hidra.Dsl.Tenancy, checks de tenant e unidade, regras tenant/*, hidra.tenant.install
├── elixir/hidra_new          archive com `mix hidra.new` (como o phx_new)
├── ts/sveltekit              pacote npm em TypeScript: can(), cliente por requisição, sessão, primitives
├── ts/sv                     add-ons do `sv` (@hidra/sv): template do front, páginas, admin no modo api
└── ts/eslint-plugin          pacote npm em TypeScript: regras do front
```

Todo o código JavaScript do ecossistema é TypeScript: os pacotes em `ts/` e o `web/` gerado
([04](04-front-sveltekit.md#typescript)). Os templates do front ficam em `elixir/hidra/priv/templates/sveltekit`,
e os do admin em `elixir/hidra_admin/priv/templates/admin` ([08](08-admin.md)). A CLI é uma só
(mix), mesmo para gerar o front ([01](01-cli-e-templates.md)).

## Formato do app gerado

Sempre um monorepo: `api/` (Phoenix/Ash) e `web/` (SvelteKit) num repositório, com um `AGENTS.md`,
um `docs/` e um `hidra.check` para os dois lados ([ADR 0007](../decisions/0007-app-gerado-sempre-em-monorepo.md)).

## Fora do escopo

- Substituir Ash ou Phoenix. O framework só configura, gera e verifica.
- Deploy e infraestrutura. Ficam em runbooks de cada projeto.
- Um admin CRUD genérico em tempo de execução. O admin sai de templates e vira código do projeto
  ([08](08-admin.md)); o AshAdmin continua sendo só uma ferramenta de desenvolvimento.
- Esconder o Ash. O código gerado é Ash comum e legível, sem macros próprias além das extensões Spark.

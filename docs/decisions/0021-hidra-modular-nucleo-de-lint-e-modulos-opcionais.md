# ADR 0021 — Hidra modular: núcleo de lint e módulos opcionais

- **Data:** 2026-11-28
- **Status:** aceita e implementada (fase 4b concluída em 2026-12-01; [plano de modularização](../plans/modularizacao.md))

## Contexto

O propósito do Hidra, nas palavras do dono do projeto: não repetir em cada projeto os módulos que
sempre se desenvolvem no Ash (autenticação, controle de usuários, admin, RBAC, tenant), mas
**escolher, por projeto, quais entram**, montados do jeito certo em Ash; e ter um **lint que barre
a IA** de sair das regras de desenvolvimento do Ash quando um módulo novo for escrito.

Os projetos variam: um é multitenant e outro não; um precisa só de API (admin e ProductUser),
autenticação e regra de negócio; outro precisa do admin LiveView.

Até a fase 4 o Hidra foi construído como um bloco só: o `hidra.install` instala contas, RBAC,
admin e Boundary juntos, e o RBAC (`Hidra.Dsl.Permissions`, `Hidra.Access`) mora no núcleo, que
todo projeto carrega como extensão do Ash. Não há como pedir "só API e autenticação" nem "sem
admin".

## Objetivo principal do núcleo

Segurar a IA quando ela implementa regra de negócio nova no projeto. Exemplo: pedido "crie um
sistema de blog usando o Hidra". O resultado tem de seguir as regras de desenvolvimento do Ash (domain, resources,
actions, policies, code interface), nascido dos geradores nativos (do Ash e do Hidra), sem módulos
inventados à mão (um `PostService` com `Repo.insert`, um schema Ecto solto).

Duas peças fazem isso. A primeira a entrar é o lint; as perguntas ficam por último no plano:

1. **Perguntas antes de gerar (por último).** Um pedido genérico não vira código direto. A documentação do
   Hidra para agentes (`AGENTS.md` do projeto e regras de uso) manda a IA perguntar ao usuário as
   escolhas que mudam a montagem, por exemplo: vários clientes no mesmo sistema (multitenant)? área
   administrativa? usuários do produto com conta (realm `product`)? login por senha, Google? API
   para um front ou outro sistema? auditoria? As respostas viram as escolhas de módulos e as flags
   dos geradores (`hidra.new --with ...`, `hidra.gen.resource --tenant`, um `hidra.plan`). Quem
   pergunta é a IA, na conversa; os comandos continuam sem prompt e recebem tudo por flag.
2. **Lint de estrutura.** O `hidra.check` acusa o que não tem a forma que os geradores produzem
   (família `struct/*`, no plano). O lint não prova que um gerador foi usado; confere o resultado e
   aponta o gerador certo na correção.

## Decisão

O Hidra passa a ser um **núcleo de lint** com **módulos opcionais**, no mesmo formato do
ecossistema Ash (cada extensão é um pacote com o próprio instalador, como `ash_authentication` e
`ash_paper_trail`):

| Pacote | Responsabilidade | Depende de |
|---|---|---|
| `hidra` (núcleo) | lint (`hidra.check`, Credo checks, Boundary, regras de uso do Ash, `hidra.explain`), infraestrutura dos geradores, `hidra.plan`, `hidra.tidy` | Ash |
| `hidra_accounts` | autenticação, `User`, realms e perfis | núcleo |
| `hidra_rbac` | perfis de acesso, catálogo de permissões, bloco `permissions`, regras `rbac/*` | accounts |
| `hidra_admin` | admin LiveView (e, na fase do front, as páginas no SvelteKit) | accounts, rbac |
| `hidra_tenant` | multitenancy por atributo e regras `tenant/*` | núcleo |
| `hidra_api` | JSON:API e contrato `openapi.json` | núcleo |
| `hidra_audit` | auditoria com AshPaperTrail | núcleo |

- Cada módulo traz o próprio `mix <módulo>.install` (Igniter, idempotente, sem prompt) e as
  próprias regras de lint. O núcleo carrega só as regras dos módulos instalados: projeto sem RBAC
  não recebe `rbac/*`.
- O `mix hidra.new` escolhe os módulos: `--with accounts,rbac,admin,audit`,
  `--with accounts,api`, `--with accounts,rbac,admin,tenant`. As dependências entre módulos
  entram sozinhas (pedir `admin` traz `accounts` e `rbac`).
- Módulo novo do projeto (pagamento, integração, notificação) segue o mesmo formato: instalador e
  regras próprias, sempre sob o lint do núcleo.
- Os pacotes ficam no mesmo repositório (`elixir/hidra_*`), com versão própria cada um.
- Ajuste (2026-11-29): `api` e `audit` ficam dentro do pacote `hidra` (uma task cada, dependências
  já opcionais), continuando opcionais pelo `--with`; viram pacote se crescerem.
- Um módulo pode ser extensão do Ash (como o RBAC hoje): o custo de acompanhar o Ash fica isolado
  no pacote, que é opcional. A troca por código Ash puro gerado no projeto continua possível
  dentro de cada módulo, sem mudar esta decisão (ver "Caminho Ash puro" no plano).

## Consequências

- O `hidra.install` deixa de ser monolítico: vira a composição dos instaladores dos módulos.
- Admin e Boundary deixam de ser obrigatórios; o Boundary fica no núcleo, ligado pelo `hidra.new`
  e oferecido ao projeto existente.
- As regras ganham dono: as de API e de uso do Ash ficam no núcleo; `rbac/*` vai para o
  `hidra_rbac`; `tenant/*` nasce no `hidra_tenant`.
- A fase 5 (front) passa a ser um módulo (`hidra_web` ou add-ons do `sv`), escolhido no
  `hidra.new`; por isso a modularização vem antes dela.
- Substitui o desenho de pacote único das ADRs [0013](0013-regras-de-api-em-extensao-de-domain-e-boundary.md)
  (onde moram as regras) e [0009](0009-repositorio-monorepo-e-distribuicao-via-git.md) (um pacote
  `hidra` mais o archive), sem mudar as regras em si.

## Como verificar

- Um teste de integração por combinação usual de módulos (`accounts,api`;
  `accounts,rbac,admin,audit`; com `tenant`) cria o projeto pelo `hidra.new` e termina passando no
  `hidra.check`.
- Projeto sem `hidra_rbac` não tem regra `rbac/*` no `mix hidra.explain --list`.
- Um projeto com um schema Ecto, um `Repo.insert` num módulo de negócio e um módulo "service"
  solto falha no `hidra.check` com as regras `struct/*`, cada achado apontando o gerador certo.
- O catálogo de perguntas (formato de máquina) lista, para cada pergunta, o módulo ou a flag que
  cada resposta liga, e o `AGENTS.md` gerado manda perguntar antes de gerar.

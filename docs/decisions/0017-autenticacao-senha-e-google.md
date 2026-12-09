# ADR 0017 — Autenticação por senha e Google; actions de login como `internal`

- **Data:** 2026-11-27
- **Status:** aceita (especificação)

## Contexto

O `hidra.install` gera as contas sobre o AshAuthentication. O instalador dele cria o `User`, o
`Token`, a action `get_by_subject` e um bypass `AshAuthentication.Checks.AshAuthenticationInteraction`,
que autoriza as actions de login quando a chamada vem do fluxo do próprio AshAuthentication.

Três fatos apareceram ao ler o instalador e as dependências (AshAuthentication 4.15.1):

- O bloco `permissions` tinha duas categorias. Uma action de login declarada com permissão quebra
  o login (quem ainda não entrou não tem papel), e declarada `public` ganha `authorize_if always()`
  e fica aberta a qualquer chamada de código.
- O AshAuthentication 4.15.1 exige `assent < 0.3.0`, e o `assent` 0.2.13 tem o CVE crítico
  EEF-CVE-2026-117656 (GHSA-9fr5-g44g-9526). O alerta cita só `Assent.Strategy.Apple`; a correção
  está na 0.3.2, que o AshAuthentication ainda não aceita.
- O `mix ash_authentication.add_strategy` instala senha, magic link e API key; o Google é montado
  à mão (guia Google do AshAuthentication: estratégia, `UserIdentity` e `register_with_google`).

## Decisão

- O bloco `permissions` ganha a categoria `internal [...]`: a action fica declarada, mas o
  transformer não gera policy para ela. Só passa por bypass: o do AshAuthentication (fluxo de
  login) ou o das permissões reservadas (ator de sistema). Qualquer outra chamada é negada.
  As policies geradas entram depois do último bypass escrito no resource (revisão de
  2026-12-09): o AshAuthentication 4.15.3 lê o usuário pelo `read` primário, sem ator, no login
  OAuth2, e a policy gerada do `read` vinda antes do bypass negava o segundo login com Google.
- O `hidra.install` aceita `--auth password,google` (padrão `password`). As actions de login das
  duas estratégias entram como `internal`.
- Google:
  - vínculo por `iss`/`sub` num resource `UserIdentity`; conta existente com o mesmo email
    verificado pelo Google é ligada (padrão do AshAuthentication para o Google);
  - **só o realm `product` (antes `client`, [ADR 0019](0019-nomes-de-realms-e-termos-do-admin.md)) aceita auto-cadastro pelo Google**: conta nova nasce `product`, com perfil
    vazio e o papel padrão do realm. Conta interna nunca nasce pelo Google; entra com ele só se já
    existe, criada por convite;
  - conta nova pelo Google nasce confirmada (`confirmed_at`, guia Google do AshAuthentication),
    senão o segundo login cai no `prevent_hijacking` da confirmação; conta existente ainda não
    confirmada continua protegida. O perfil sai do realm da conta gravada e só é criado se ela
    não tem um (`ManageProfile`): a conta ligada mantém realm e perfil (revisão de 2026-12-04);
  - client ID, secret e redirect URI vêm do ambiente, pelo módulo `Secrets`;
  - `hashed_password` aceita nulo, para contas só com Google.
- `--auth apple` é recusado com mensagem citando o CVE, até o AshAuthentication aceitar o
  `assent` corrigido.

## Consequências

- `rbac/every-action-covered` continua cobrindo o `User` inteiro, sem abrir as actions de login.
- O botão "Entrar com Google" e o retorno do callback para o BFF entram na fase 5 (front).
- Ao subir o AshAuthentication na matriz, conferir o `assent` e retirar a recusa do Apple.

## Como verificar

- Teste: action em `internal` é negada para um ator comum e passa para o ator de sistema.
- Teste do instalador: com `--auth password,google`, o `User` tem as actions de login em
  `internal`, existe `UserIdentity` e `register_with_google` cria a conta como `client`.
- `--auth apple` sai com código 1 e cita o CVE.

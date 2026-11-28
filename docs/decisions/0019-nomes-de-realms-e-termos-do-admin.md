# ADR 0019 — Realms `backoffice` e `product`; termos do admin

- **Data:** 2026-11-28
- **Status:** aceita (implementada)

## Contexto

Os realms padrão se chamavam `internal` e `client`, e o admin mostrava os nomes técnicos (papel,
realm, os átomos do realm, `create`/`update` no histórico, o nome cru do atributo). O dono do
projeto padronizou os nomes do código e da interface.

## Decisão

Realms (código):

| Conta | Realm | Aplicação (tela) | Aba em Contas |
|---|---|---|---|
| StaffUser | `backoffice` (antes `internal`) | Backoffice | Equipe interna |
| ProductUser | `product` (antes `client`) | Produto | Usuários do produto |

StaffUser e ProductUser são os nomes das contas de cada realm, não resources separados: continua um
`User` com um perfil por realm ([ADR 0015](0015-usuario-unico-com-perfil-por-realm.md)), agora
`BackofficeProfile` e `ProductProfile`. O auto-cadastro (senha e Google) nasce em `product`.

Termos da interface:

| No código | Na interface | Significado |
|---|---|---|
| `Role` | Perfil de acesso | Conjunto de permissões atribuído a uma conta (Dono, Editor, Membro) |
| `Permission` | Permissão | Autoriza uma operação (criar convites, editar contas) |
| `realm` | Aplicação | Onde a conta autentica: Backoffice ou Produto |

- Menu, título e trilha: "Perfis de acesso"; botão "Novo perfil"; na edição, "Permissões".
- Coluna dos botões Editar e Excluir: "Ações".
- Histórico: "Criação", "Edição" e "Exclusão" (pelo tipo da action).
- Rótulos de campo por resource com `mix hidra.gen.admin ... --labels note:Nota`, usados no detalhe e
  no histórico.

Ficam com o nome técnico: os módulos `Role` e `Permission`, a categoria `internal [...]` do bloco
`permissions` (actions só por bypass, não é realm) e a permissão reservada `internal_owner`.

## Consequências

- Os rótulos dos realms ficam em `MeuAppWeb.Admin.Realms`, gerado e editável; realm sem rótulo
  aparece capitalizado.
- Migração de dados: nenhum banco tinha `internal` ou `client` gravados (os projetos de teste usam
  ETS e são recriados a cada rodada), então não houve migração. Num projeto com dados, a troca é um
  `UPDATE` das colunas `realm` das contas e dos papéis e o rename das tabelas de perfil, numa
  migração revisada; os vínculos (`role_id`, `user_id`) não mudam.

## Como verificar

- `mix test`: fixtures e testes usam `:backoffice` e `:product`.
- `test/integration/hidra_admin_test.exs`: o projeto gerado tem `realms: [:backoffice, :product]` e
  as telas passam nos testes gerados ("Perfil atribuído.").

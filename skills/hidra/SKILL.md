---
name: hidra
description: Cria e evolui projetos com o Hidra (framework para Phoenix + Ash), do zero até o sistema rodando. Confere e instala o que falta, pergunta ao usuário pelo catálogo do próprio Hidra, roda `mix hidra.new` (backend api/ com contas, perfis de acesso, permissões, admin, API e o front web/ SvelteKit), sobe a API e o front e entrega as URLs. Também cobre só a API, o Hidra num projeto existente, o front num repositório separado e o admin. Use quando o usuário mencionar o Hidra ("hidra", "hidra.new", "projeto com o Hidra", "hidra.gen") ou pedir um projeto pelo Hidra.
---

# Hidra

Dois usos:

- **Executar:** o agente faz o caminho inteiro, sem configuração manual: prepara a máquina,
  pergunta, cria, sobe e verifica ([Fluxo principal](#fluxo-principal-projeto-novo)).
- **Consultar:** um orquestrador lê só o contrato dos comandos (o que cada um recebe, o JSON que
  devolve, os códigos de saída) e monta o próprio plano:
  [references/comandos.md](references/comandos.md).

Cada comando do Hidra roda sem prompt e termina com JSON; leia o JSON em vez de supor.

| Pedido | Onde |
|---|---|
| Contrato dos comandos (entradas, saídas JSON, códigos de saída) | [references/comandos.md](references/comandos.md) |
| Projeto novo (backend, com ou sem front) | [Fluxo principal](#fluxo-principal-projeto-novo) abaixo |
| Só a API (com ou sem monorepo), API + admin + cliente TypeScript, Hidra num projeto existente | [references/novo-projeto.md](references/novo-projeto.md) |
| Front (modos, base visual, repositório separado, páginas) | [references/front.md](references/front.md) |
| Admin LiveView | [references/admin.md](references/admin.md) |
| Trabalhar dentro de um projeto (geradores, regras, check) | [references/usage-rules.md](references/usage-rules.md) e [references/usage-rules/regras.md](references/usage-rules/regras.md) |

## Fluxo principal: projeto novo

### 1. Preparar a máquina

```bash
bash <diretório desta skill>/scripts/preflight.sh --install --front
```

Devolve `{"ok":...,"missing":[...],"installed":[...],"db_port":...,"api_port":...,"web_port":...,"notes":[...]}`.

- Instala sozinho os archives que faltam (`phx_new`, `igniter_new`, `hidra_new`).
- `missing` não vazio: Elixir 1.18+, Docker rodando ou Bun faltando. Diga ao usuário o item e
  a correção que o script devolveu, e pare até ele resolver (sem front, `--front-mode none`
  dispensa o Bun).
- Guarde `db_port`, `api_port` e `web_port`: são as primeiras portas livres. Não mexa em
  serviços que já ocupam as padrão.

### 2. Perguntar ao usuário

```bash
mix hidra.new --questions
```

Devolve o catálogo de perguntas em JSON: cada uma com o texto, o porquê e o efeito de cada
resposta nas flags (`with`, `realms`, `auth`...). Faça ao usuário as perguntas que o pedido não
respondeu (uma ferramenta de perguntas, várias de uma vez), monte as flags pelas respostas e
pergunte também:

- o nome do projeto (vira o diretório; em snake_case, o app OTP);
- o front: `bff` (padrão, o servidor do SvelteKit fala com a API e o token fica em cookie
  httpOnly), `public` (app estático em outro domínio, Capacitor) ou `none`;
- a base visual, se houver front: `shadcn` (padrão no bff), `daisyui` ou `tailwind` (padrão no
  public).

Não presuma resposta que o usuário não deu.

### 3. Criar

No diretório onde o projeto deve nascer (demora alguns minutos; rode em segundo plano):

```bash
mix hidra.new <nome> --with <módulos> --front-mode <modo> --ui <base> --db-port <db_port>
```

Faz tudo: a raiz do monorepo (`AGENTS.md`, `docs/`, `docker-compose.yml`), o `api/`, o
`web/`, o Postgres no Docker, `ash.setup`, o seed (papéis do sistema e a conta de dono de dev)
e o `hidra.check`. A última linha é JSON:

- `{"ok":true,"steps":[...],"next":[...],"front":{...},"dev_account":...}`: siga.
- `{"ok":false,"step":"<passo>","output":"..."}`: leia o `output`, corrija a causa (porta,
  Docker, versão) e rode de novo num diretório vazio (apague o que ficou pela metade, com o
  usuário de acordo).

### 4. Subir

Em segundo plano, cada um no seu diretório:

```bash
cd <nome>/api && PORT=<api_port> mix phx.server
cd <nome>/web && printf 'API_URL=http://localhost:<api_port>\n' > .env && bun run dev --port <web_port> --strictPort
```

No modo `public`, se `web_port` não for 5173, acrescente a origem ao `cors_origins` do
`api/config/dev.exs` antes de subir a API.

### 5. Verificar e entregar

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:<api_port>/api/session   # 401 sem token
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:<web_port>/login         # 200
```

Entregue ao usuário: as URLs (front em `http://localhost:<web_port>`, admin em
`http://localhost:<api_port>/admin`), onde está a conta de dono de dev
(`api/priv/repo/seeds.exs`, sem repetir a senha no chat), os comandos para subir de novo e o
próximo passo (o primeiro resource:
`cd <nome>/api && mix hidra.gen.resource Dominio.Recurso --attrs campo:tipo --yes`).

Daqui em diante, dentro do projeto, siga o `AGENTS.md` gerado e
[references/usage-rules.md](references/usage-rules.md).

## Nunca

- Escrever código que um gerador do Hidra faz (`mix hidra.gen --list --format json`).
- Repetir no chat a senha da conta de dev, ou parar serviços do usuário para liberar porta.
- Dar o trabalho por pronto sem `cd api && mix hidra.check --format json` passando.

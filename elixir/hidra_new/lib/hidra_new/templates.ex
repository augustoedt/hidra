defmodule HidraNew.Templates do
  @moduledoc "Arquivos da raiz do monorepo gerado pelo `mix hidra.new`."

  @doc "Lista de `{caminho relativo, conteúdo}`."
  @spec root(map()) :: [{String.t(), String.t()}]
  def root(opts) do
    [
      {"AGENTS.md", agents(opts)},
      {"README.md", readme(opts)},
      {"docs/README.md", docs_index(opts)},
      {"docs/checkpoints/project-state.md", checkpoint(opts)},
      {"docs/decisions/README.md",
       "# Decisões\n\nUm arquivo por decisão (ADR): data, contexto, decisão, consequências e como verificar.\n"},
      {"docker-compose.yml", compose(opts)},
      {".gitignore", "/api/_build/\n/api/deps/\n.DS_Store\n"}
    ]
    |> Enum.reject(fn {file, _} -> single?(opts) and file == ".gitignore" end)
  end

  # No layout single (ADR 0026) o Phoenix está na raiz: sem `cd api`, sem o prefixo `api/`, e o
  # `.gitignore` é o do Phoenix.
  defp single?(opts), do: Map.get(opts, :layout) == "single"

  @doc false
  def cd(opts), do: if(single?(opts), do: "", else: "cd api && ")

  @doc false
  def at(opts, path), do: if(single?(opts), do: path, else: "api/" <> path)

  defp agents(opts) do
    """
    # #{opts.name}

    Projeto criado pelo `mix hidra.new` (Phoenix, Ash e Hidra). #{if single?(opts), do: "Backend na raiz", else: "Backend em `api/`"}#{if opts[:front], do: "; front em `web/`", else: ""}.

    Antes de mexer: leia `docs/README.md` e `docs/checkpoints/project-state.md`.

    ## Como trabalhar

    - Pedido genérico ("crie um blog", "um cadastro de pedidos"): antes de gerar, rode
      `#{cd(opts)}mix hidra.gen --questions --format json`, faça ao usuário as perguntas que valem e
      monte o plano com as respostas. Não presuma uma resposta.
    - Código novo nasce dos geradores, não à mão: `#{cd(opts)}mix hidra.gen --list --format json`.
      Vários de uma vez: um plano JSON e `mix hidra.plan apply plano.json --yes`.
    - Toda action declara quem pode chamá-la no bloco `permissions` (permissão do catálogo,
      `public`, `own` ou `internal`).
    - A web chama só a code interface dos domains (o Boundary barra resource e `Repo` na web).
    #{tenant_rule(opts)}    - Antes de terminar: `#{cd(opts)}mix hidra.check --format json`. Um achado diz a regra, o motivo
      e como corrigir; `mix hidra.explain <regra>` dá o texto completo.
    - Regras do Hidra para agentes: `#{at(opts, "deps/hidra/usage-rules/regras.md")}`.
    """
  end

  defp readme(opts) do
    """
    # #{opts.name}

    #{if single?(opts), do: "Phoenix, Ash e Hidra na raiz", else: "Monorepo: `api/` (Phoenix, Ash e Hidra)"}#{if opts[:front], do: " e `web/` (SvelteKit, modo `#{opts.front}`)", else: ""}.

    ## Rodar

    ```bash
    docker compose up -d --wait      # Postgres na porta #{opts.db_port}
    #{if single?(opts), do: "", else: "cd api\n"}mix ash.setup
    mix run priv/repo/seeds.exs      # papéis do sistema e, com rbac, a conta de dono de dev
    mix phx.server                   # http://localhost:4000#{if "admin" in opts.modules, do: ", admin em /admin", else: ""}
    ```
    #{owner(opts)}#{front(opts)}
    ## Verificar

    ```bash
    #{cd(opts)}mix hidra.check        # também o check, o lint e os testes do web/
    ```
    """
  end

  defp front(%{front: mode}) when is_binary(mode) do
    """

    ## Front (`web/`, modo `#{mode}`)

    ```bash
    cd web
    cp .env.example .env             # API_URL do backend
    bun run dev                      # http://localhost:5173
    bun run test                     # testes unitários (Vitest)
    bunx playwright install chromium # uma vez
    E2E_EMAIL=... E2E_PASSWORD=... bun run test:e2e   # ponta a ponta, com o backend de pé
    ```
    """
  end

  defp front(_opts), do: ""

  defp owner(opts) do
    if "rbac" in opts.modules do
      """

      Em desenvolvimento, o seed cria a conta de dono do backoffice: o email e a senha (só deste
      projeto) estão em `#{at(opts, "priv/repo/seeds.exs")}`. Em produção o seed não cria conta: registre-a
      em `/register` e dê a ela o perfil de acesso `owner` do realm `backoffice` pelo console
      (`iex -S mix`), com o ator de sistema do Hidra.
      """
    else
      ""
    end
  end

  defp docs_index(opts) do
    """
    # Documentação de #{opts.name}

    ## Como navegar

    Comece por [checkpoints/project-state.md](checkpoints/project-state.md).

    ## Pastas

    - `checkpoints/`: [project-state.md](checkpoints/project-state.md), o estado atual do projeto.
    - `decisions/`: decisões (ADRs), uma por arquivo ([índice](decisions/README.md)).
    """
  end

  defp checkpoint(opts) do
    """
    # Estado do projeto

    ## Onde estamos

    Projeto criado pelo `mix hidra.new` com os módulos do Hidra: #{modules_text(opts)}.
    Boundary ligado. Novo módulo: `mix hidra.install --with <módulo> --yes` (ADR 0021 do Hidra).

    ## Próximo passo

    #{email_step(opts)}- Criar o primeiro domain e resources com `mix hidra.gen.resource`.
    """
  end

  defp tenant_rule(opts) do
    if "tenant" in opts.modules,
      do:
        "- Multitenant: todo resource novo é `--tenant` (dado de cliente) ou `--global \"ADR-0001: " <>
          "motivo\"` (dado da plataforma, com ADR em `docs/decisions/`). O tenant vem da conta logada " <>
          "(`current_scope`), nunca de parâmetro.\n",
      else: ""
  end

  defp email_step(opts) do
    if "accounts" in opts.modules,
      do:
        "- Configurar o envio de email: os senders do AshAuthentication " <>
          "(`#{at(opts, "lib/*/accounts/user/senders/")}`) só registram no log; procure \"Pendente\".\n",
      else: ""
  end

  defp modules_text(%{modules: []}), do: "nenhum (só o núcleo de lint)"
  defp modules_text(opts), do: Enum.join(opts.modules, ", ")

  defp compose(opts) do
    """
    services:
      postgres:
        image: postgres:16
        environment:
          POSTGRES_USER: postgres
          POSTGRES_PASSWORD: postgres
        ports:
          - "#{opts.db_port}:5432"
        healthcheck:
          test: ["CMD-SHELL", "pg_isready -U postgres"]
          interval: 2s
          timeout: 5s
          retries: 15
        volumes:
          - pgdata:/var/lib/postgresql/data

    volumes:
      pgdata:
    """
  end
end

defmodule HidraNew.Questions do
  @moduledoc """
  Perguntas antes de criar o projeto (fase 4b, etapa 8): o que a IA pergunta ao usuário quando o
  pedido é genérico ("crie um sistema de blog"), para montar o `mix hidra.new` em vez de presumir
  os módulos. `mix hidra.new --questions` imprime o catálogo em JSON.

  Efeitos de uma resposta: `with` (módulos do `--with`), `realms` e `auth` (valores das opções) e
  `after` (comandos a rodar em `api/` depois de criar o projeto). `when` liga a pergunta à resposta
  de outra. As perguntas da parte de negócio (cada recurso) estão no projeto:
  `mix hidra.gen --questions --format json`.
  """

  @questions [
    %{
      id: "login",
      text: "O sistema tem usuários que entram com login?",
      why: "Liga o módulo accounts: autenticação, conta única e perfis por tipo de conta.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["accounts"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "permissions",
      text:
        "Usuários diferentes podem fazer coisas diferentes (perfis de acesso com permissões)?",
      why: "Liga o rbac: perfis editáveis no banco e um catálogo de permissões.",
      when: %{"login" => "sim"},
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["rbac"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "product_accounts",
      text:
        "Além da equipe interna, os usuários do produto (clientes, leitores) têm conta própria?",
      why:
        "Define os tipos de conta (realms): backoffice para a equipe, product para os usuários do produto.",
      when: %{"login" => "sim"},
      answers: [
        %{value: "sim", label: "Sim", effect: %{realms: "backoffice,product"}},
        %{value: "nao", label: "Não, só a equipe", effect: %{realms: "backoffice"}}
      ]
    },
    %{
      id: "auth",
      text: "Como os usuários entram: com senha, com Google ou os dois?",
      why: "Estratégias do AshAuthentication.",
      when: %{"login" => "sim"},
      answers: [
        %{value: "senha", label: "Senha", effect: %{auth: "password"}},
        %{value: "google", label: "Google", effect: %{auth: "google"}},
        %{value: "os_dois", label: "Os dois", effect: %{auth: "password,google"}}
      ]
    },
    %{
      id: "admin",
      text:
        "A equipe precisa de uma área administrativa (painel, contas, perfis de acesso, telas por recurso)?",
      why: "Liga o admin LiveView, que traz accounts e rbac.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["admin"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "api",
      text: "Um app, um front separado ou outro sistema vai consumir os dados por API?",
      why: "Liga a JSON:API, o contrato openapi.json e, com login, o login pela API com token.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["api"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "typescript",
      text:
        "O front (web) ou um app (celular) vai ser escrito em TypeScript e falar com o backend?",
      why:
        "Liga o cliente TypeScript (ash_typescript): funções tipadas por action, pelo HTTP com token e por Channel.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["typescript"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "ratelimit",
      text: "O sistema vai ficar aberto na internet (login público, API usada por apps de fora)?",
      why:
        "Liga o ratelimit (ash_rate_limiter): o login, o cadastro e a troca de senha nascem com limite " <>
          "de tentativas (contra força bruta), e os geradores aceitam --rate-limit.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["ratelimit"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "storage",
      text: "O sistema vai guardar arquivos enviados (fotos, documentos, comprovantes)?",
      why:
        "Liga o storage (ash_storage): anexos nos resources com permissão, Disk em dev, S3 em produção.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["storage"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "tenant",
      text:
        "Vários clientes (empresas) vão usar o mesmo sistema, cada um vendo só os próprios dados?",
      why: "Liga o tenant: multitenancy por atributo, isolamento testado e as regras tenant/*.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["tenant"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "units",
      text: "Dentro de cada cliente, há partes que não se veem entre si (filiais, setores)?",
      why: "Cria a unidade dentro do tenant; a conta presa a uma unidade só alcança a própria.",
      when: %{"tenant" => "sim"},
      answers: [
        %{
          value: "sim",
          label: "Sim",
          effect: %{after: ["mix hidra.tenant.install --units --yes"]}
        },
        %{value: "nao", label: "Não", effect: %{}}
      ]
    },
    %{
      id: "audit",
      text: "Precisa saber quem mudou o quê e quando (histórico de alterações)?",
      why: "Liga a auditoria com AshPaperTrail.",
      when: nil,
      answers: [
        %{value: "sim", label: "Sim", effect: %{with: ["audit"]}},
        %{value: "nao", label: "Não", effect: %{}}
      ]
    }
  ]

  @doc "Catálogo das perguntas do projeto."
  @spec list() :: [map()]
  def list, do: @questions

  @doc """
  Monta as opções do `mix hidra.new` a partir das respostas (`%{"login" => "sim", ...}`), seguindo
  as condições: `%{with: [...], realms: ..., auth: ..., after: [...]}`.
  """
  @spec options(map()) :: map()
  def options(answers) do
    Enum.reduce(@questions, %{with: [], after: []}, fn question, acc ->
      with true <- applies?(question, answers),
           value when is_binary(value) <- answers[question.id],
           %{effect: effect} <- Enum.find(question.answers, &(&1.value == value)) do
        acc
        |> Map.update!(:with, &Enum.uniq(&1 ++ Map.get(effect, :with, [])))
        |> Map.update!(:after, &(&1 ++ Map.get(effect, :after, [])))
        |> Map.merge(Map.take(effect, [:realms, :auth]))
      else
        _ -> acc
      end
    end)
  end

  defp applies?(%{when: nil}, _answers), do: true

  defp applies?(%{when: conditions}, answers),
    do: Enum.all?(conditions, fn {id, value} -> answers[id] == value end)
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Permission do
    @shortdoc "Acrescenta uma permissão ao catálogo"

    @moduledoc """
    Acrescenta uma permissão ao catálogo (`<App>.Access.Permission`, um `Ash.Type.Enum`), com a
    descrição que a tela de papéis mostra.

        mix hidra.gen.permission invitations_send "Enviar convites" --yes

    Idempotente: permissão que já existe fica como está. Depois, use a permissão no bloco
    `permissions` de um resource (`action :nome, :invitations_send`).
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.{Function, Keyword, List}

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:name, {:description, optional: true}],
        schema: [yes: :boolean],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      name = String.to_atom(igniter.args.positional.name)
      description = igniter.args.positional[:description] || to_string(name)
      catalog = Gen.catalog(igniter)

      case Gen.exists?(igniter, catalog) do
        {false, igniter} ->
          Igniter.add_issue(
            igniter,
            "#{inspect(catalog)} não existe. Rode `mix hidra.install --yes` antes de criar permissões."
          )

        {true, igniter} ->
          if Gen.source(igniter, catalog) =~ ~r/\b#{name}\b/ do
            igniter
          else
            Igniter.Project.Module.find_and_update_module!(
              igniter,
              catalog,
              &add_value(&1, name, description)
            )
          end
      end
    end

    defp add_value(zipper, name, description) do
      with {:ok, zipper} <- Igniter.Code.Module.move_to_use(zipper, Ash.Type.Enum),
           {:ok, zipper} <- Function.move_to_nth_argument(zipper, 1),
           {:ok, values} <- Keyword.get_key(zipper, :values) do
        case Keyword.set_keyword_key(values, name, description) do
          {:ok, zipper} -> {:ok, zipper}
          :error -> List.append_new_to_list(values, name)
        end
      else
        _ -> {:warning, "não achei `use Ash.Type.Enum, values: [...]` no catálogo"}
      end
    end
  end
end

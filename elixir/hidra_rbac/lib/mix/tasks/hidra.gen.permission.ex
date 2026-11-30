if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Permission do
    @shortdoc "Acrescenta uma permissão ao catálogo"

    @moduledoc """
    Acrescenta uma permissão ao catálogo (`<App>.Access.Permission`, um `Ash.Type.Enum`), com a
    descrição que a tela de papéis mostra.

        mix hidra.gen.permission invitations_send "Enviar convites" --yes
        mix hidra.gen.permission invitations_read "Ver convites" --area Convites --yes

    `--area` dá nome à área da permissão (o prefixo, `invitations`) na tela de perfis de acesso,
    se ela ainda não tiver um. Idempotente: permissão que já existe fica como está. Depois, use a permissão no bloco
    `permissions` de um resource (`action :nome, :invitations_send`).
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.{Common, Function, Keyword, List}
    require Common

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:name, {:description, optional: true}],
        schema: [area: :string, yes: :boolean],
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
          igniter
          |> add_permission(catalog, name, description)
          |> add_area(catalog, name, igniter.args.options[:area])
      end
    end

    defp add_permission(igniter, catalog, name, description) do
      if Gen.source(igniter, catalog) =~ ~r/\b#{name}\b/,
        do: igniter,
        else:
          Igniter.Project.Module.find_and_update_module!(
            igniter,
            catalog,
            &add_value(&1, name, description)
          )
    end

    defp add_area(igniter, _catalog, _name, nil), do: igniter

    defp add_area(igniter, catalog, name, area) do
      prefix = name |> to_string() |> String.split("_") |> hd() |> String.to_atom()

      cond do
        Gen.source(igniter, catalog) =~ ~r/@areas\s*\[[^\]]*\b#{prefix}:/ ->
          igniter

        not (Gen.source(igniter, catalog) =~ "@areas") ->
          Igniter.add_warning(
            igniter,
            "#{inspect(catalog)} não tem `@areas`: o nome da área #{prefix} ficou de fora."
          )

        true ->
          Igniter.Project.Module.find_and_update_module!(
            igniter,
            catalog,
            &set_area(&1, prefix, area)
          )
      end
    end

    defp set_area(zipper, prefix, area) do
      with {:ok, zipper} <- Common.move_to_pattern(zipper, {:@, _, [{:areas, _, [_]}]}),
           zipper = zipper |> Sourceror.Zipper.down() |> Sourceror.Zipper.down(),
           {:ok, zipper} <- Keyword.set_keyword_key(zipper, prefix, area) do
        {:ok, zipper}
      else
        _ -> {:warning, "não consegui acrescentar a área #{prefix} em `@areas`"}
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

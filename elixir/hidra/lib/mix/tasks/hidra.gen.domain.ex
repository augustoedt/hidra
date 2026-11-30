if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Domain do
    @shortdoc "Cria um domain com as regras do Hidra"

    @moduledoc """
    Cria um domain Ash com a extensão `Hidra.Domain` (regras de API e de autorização).

        mix hidra.gen.domain Invitations --yes   # cria MeuApp.Invitations

    Compõe `ash.gen.domain` (que registra o domain em `:ash_domains`) e `ash.extend`. Idempotente.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:domain],
        schema: [yes: :boolean],
        aliases: [y: :yes],
        composes: ["ash.gen.domain", "ash.extend"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      domain = module(igniter, igniter.args.positional.domain)

      {exists?, igniter} = Gen.exists?(igniter, domain)

      igniter
      |> then(
        &if(exists?,
          do: &1,
          else:
            &1
            |> Igniter.compose_task("ash.gen.domain", [inspect(domain)])
            |> Gen.add_moduledoc(
              domain,
              "Domain #{List.last(Module.split(domain))}: resources e code interface."
            )
        )
      )
      |> Igniter.compose_task("ash.extend", [inspect(domain), "Hidra.Domain"])
      |> Gen.add_boundary_export(Gen.prefix(igniter), relative(domain, Gen.prefix(igniter)))
    end

    defp relative(domain, app),
      do: domain |> inspect() |> String.replace_prefix(inspect(app) <> ".", "")

    @doc false
    def module(igniter, name) do
      prefix = Gen.prefix(igniter)
      parsed = Igniter.Project.Module.parse(name)

      if String.starts_with?(inspect(parsed), inspect(prefix) <> "."),
        do: parsed,
        else: Module.concat(prefix, parsed)
    end
  end
end

defmodule Hidra.Dsl.Permissions.Verifiers.NoRoleCheck do
  @moduledoc """
  Regra `rbac/no-role-check`: nenhuma policy do resource compara o papel do ator
  (`actor_attribute_equals(:role, …)` ou `^actor(:role)` numa expressão). Quem decide é a
  permissão; o papel é só o conjunto editável de permissões.

  `^actor(:role)` vira `{:_actor, :role}` na expressão (`Ash.Expr.actor/1`); a regra procura esse
  termo em qualquer check da policy.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Spark.Dsl.Extension

  @impl true
  def verify(dsl) do
    dsl
    |> Extension.get_entities([:policies])
    |> Enum.flat_map(&flatten/1)
    |> Enum.filter(&role_check?/1)
    |> Enum.map(fn policy ->
      Verifier.error(
        "rbac/no-role-check",
        dsl,
        "a policy #{inspect(policy.description || policy.condition)} compara o papel do ator",
        [:policies],
        Verifier.anno(policy)
      )
    end)
    |> Verifier.result()
  end

  defp flatten(%Ash.Policy.PolicyGroup{policies: policies}),
    do: Enum.flat_map(policies, &flatten/1)

  defp flatten(policy), do: [policy]

  defp role_check?(policy) do
    checks =
      List.wrap(policy.condition) ++
        Enum.map(List.wrap(policy.policies), &{&1.check_module, &1.check_opts})

    Enum.any?(checks, &mentions_role?/1)
  end

  defp mentions_role?({Ash.Policy.Check.ActorAttributeEquals, opts}),
    do: opts[:attribute] == :role

  defp mentions_role?(term), do: actor_role?(term)

  defp actor_role?({:_actor, :role}), do: true
  defp actor_role?({:_actor, [:role | _]}), do: true

  defp actor_role?(tuple) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> Enum.any?(&actor_role?/1)

  defp actor_role?(list) when is_list(list), do: Enum.any?(list, &actor_role?/1)

  defp actor_role?(%_{} = struct),
    do: struct |> Map.from_struct() |> Map.values() |> actor_role?()

  defp actor_role?(map) when is_map(map), do: map |> Map.values() |> actor_role?()
  defp actor_role?(_), do: false
end

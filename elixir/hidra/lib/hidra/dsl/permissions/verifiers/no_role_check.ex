defmodule Hidra.Dsl.Permissions.Verifiers.NoRoleCheck do
  @moduledoc """
  Regra `rbac/no-role-check`: nenhuma policy do resource compara um atributo de papel do ator
  (`actor_attribute_equals(:role, …)` ou `^actor(:role)` numa expressão). Os atributos vigiados
  vêm de `config :hidra, :role_attributes` (padrão `[:role, :admin?, :is_admin, :superuser?]`). Quem decide é a
  permissão; o papel é só o conjunto editável de permissões.

  `^actor(:role)` vira `{:_actor, :role}` na expressão (`Ash.Expr.actor/1`); a regra procura esse
  termo em qualquer check da policy.
  """

  @default_role_attributes [:role, :admin?, :is_admin, :superuser?]

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Spark.Dsl.Extension

  @impl true
  def verify(dsl) do
    dsl
    |> Extension.get_entities([:policies])
    |> Enum.flat_map(&flatten/1)
    |> Enum.filter(&role_check?(&1, role_attributes()))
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

  @doc "Atributos de papel vigiados."
  @spec role_attributes() :: [atom()]
  def role_attributes,
    do: Application.get_env(:hidra, :role_attributes, @default_role_attributes)

  defp role_check?(policy, attributes) do
    checks =
      List.wrap(policy.condition) ++
        Enum.map(List.wrap(policy.policies), &{&1.check_module, &1.check_opts})

    Enum.any?(checks, &mentions_role?(&1, attributes))
  end

  defp mentions_role?({Ash.Policy.Check.ActorAttributeEquals, opts}, attributes),
    do: opts[:attribute] in attributes

  defp mentions_role?(term, attributes), do: actor_role?(term, attributes)

  defp actor_role?({:_actor, field}, attributes) when is_atom(field), do: field in attributes
  defp actor_role?({:_actor, [field | _]}, attributes), do: field in attributes

  defp actor_role?(tuple, attributes) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> Enum.any?(&actor_role?(&1, attributes))

  defp actor_role?(list, attributes) when is_list(list),
    do: Enum.any?(list, &actor_role?(&1, attributes))

  defp actor_role?(%_{} = struct, attributes),
    do: struct |> Map.from_struct() |> Map.values() |> actor_role?(attributes)

  defp actor_role?(map, attributes) when is_map(map),
    do: map |> Map.values() |> actor_role?(attributes)

  defp actor_role?(_, _attributes), do: false
end

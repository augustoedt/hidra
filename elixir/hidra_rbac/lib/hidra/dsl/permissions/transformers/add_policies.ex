defmodule Hidra.Dsl.Permissions.Transformers.AddPolicies do
  @moduledoc """
  Gera as policies do bloco `permissions`.

  Junta as linhas por action e gera uma policy para cada conjunto de checagens: dentro de uma
  policy as checagens valem com OU (tem a permissão, ou é o próprio ator), e policies diferentes
  valeriam com E. `public` vira `authorize_if always()`; `internal` não gera policy; `own` vira
  `authorize_if expr(id == ^actor(:id))` ou `relates_to_actor_via(via)`, precedido de
  `forbid_unless Hidra.Access.Checks.Active` para conta suspensa.

  Roda antes dos transformers do `Ash.Policy.Authorizer`, para as policies geradas entrarem nos
  caches de policy (`AddMissingFieldPolicies`, `CacheFieldPolicies` e o persister
  `CachePolicyExpressions`). O `Ash.Resource.Builder` não tem helper para policies, então elas
  são montadas com `Spark.Dsl.Transformer.build_entity/4` sobre a seção `policies` do authorizer.
  """

  use Spark.Dsl.Transformer

  alias Hidra.Access.Checks.{Active, Can}
  alias Hidra.Dsl.Permissions.{Action, Info, Internal, Own, Public}
  alias Spark.Dsl.Transformer

  @impl true
  def before?(Ash.Policy.Authorizer.Transformers.AddMissingFieldPolicies), do: true
  def before?(Ash.Policy.Authorizer.Transformers.CacheFieldPolicies), do: true
  def before?(_), do: false

  @impl true
  def transform(dsl_state) do
    groups = dsl_state |> Info.permissions() |> group()

    with {:ok, bypass} <- policy(:reserved_bypass),
         {:ok, generated} <- build_all(groups) do
      {:ok, put_policies(dsl_state, order(bypass, generated, policies(dsl_state)))}
    end
  end

  # Um bypass só dispensa as policies que vêm depois dele. Ordem: o bypass das permissões
  # reservadas; as policies escritas no resource até o último bypass delas (o do
  # AshAuthentication no `User`, que lê o usuário sem ator no login); as geradas; o resto das
  # escritas, na ordem original. Com as geradas antes, a leitura do login era negada.
  defp order(bypass, generated, written) do
    {head, tail} =
      case written |> Enum.with_index() |> Enum.filter(&bypass?(elem(&1, 0))) |> List.last() do
        nil -> {[], written}
        {_last, index} -> Enum.split(written, index + 1)
      end

    [bypass] ++ head ++ generated ++ tail
  end

  defp bypass?(%{bypass?: true}), do: true
  defp bypass?(_policy), do: false

  defp build_all(groups) do
    Enum.reduce_while(groups, {:ok, []}, fn group, {:ok, acc} ->
      case policy(group) do
        {:ok, built} -> {:cont, {:ok, acc ++ [built]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp policies(dsl_state), do: Transformer.get_entities(dsl_state, [:policies])

  defp put_policies(dsl_state, policies) do
    Map.update(dsl_state, [:policies], %{entities: policies, opts: []}, fn section ->
      Map.put(section, :entities, policies)
    end)
  end

  # Uma checagem por linha que cita a action; actions com as mesmas checagens dividem a policy.
  defp group(entries) do
    entries
    |> Enum.reject(&match?(%Internal{}, &1))
    |> Enum.flat_map(fn entry -> Enum.map(entry.actions, &{&1, check(entry)}) end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.group_by(fn {_action, checks} -> Enum.sort(Enum.uniq(checks)) end, &elem(&1, 0))
    |> Enum.map(fn {checks, actions} -> {Enum.sort(actions), checks} end)
    |> Enum.sort()
  end

  defp check(%Action{permission: permission}), do: {:permission, permission}
  defp check(%Public{}), do: :public
  defp check(%Own{via: via}), do: {:own, via}

  # Quem tem uma permissão reservada (super usuário ou ator de sistema) passa por todas as
  # policies do resource (ADR 0016).
  defp policy(:reserved_bypass) do
    checks =
      Enum.map(Hidra.Access.reserved_permissions(), fn permission ->
        Transformer.build_entity!(Ash.Policy.Authorizer, [:policies, :bypass], :authorize_if,
          check: {Can, permission: permission}
        )
      end)

    Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :bypass,
      condition: [{Ash.Policy.Check.Static, result: true}],
      policies: checks,
      description: "hidra: permissões reservadas"
    )
  end

  defp policy({actions, checks}) do
    own? = Enum.any?(checks, &match?({:own, _}, &1))
    guard = if own?, do: [{:forbid_unless, Active}], else: []

    with {:ok, built} <- build_checks(guard ++ Enum.map(checks, &{:authorize_if, &1})) do
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :policy,
        condition: [{Ash.Policy.Check.Action, action: actions}],
        policies: built,
        description: "hidra: " <> Enum.map_join(checks, " ou ", &describe/1),
        error_message: &Can.error_message/2
      )
    end
  end

  defp build_checks(checks) do
    Enum.reduce_while(checks, {:ok, []}, fn {type, check}, {:ok, acc} ->
      case Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], type,
             check: check_ref(check)
           ) do
        {:ok, built} -> {:cont, {:ok, acc ++ [built]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp check_ref(Active), do: Active
  defp check_ref({:permission, permission}), do: {Can, permission: permission}
  defp check_ref(:public), do: {Ash.Policy.Check.Static, result: true}
  defp check_ref({:own, nil}), do: {Ash.Policy.Check.Expression, expr: own_expr()}

  defp check_ref({:own, via}),
    do: {Ash.Policy.Check.RelatesToActorVia, relationship_path: [via]}

  defp own_expr do
    require Ash.Expr
    Ash.Expr.expr(id == ^Ash.Expr.actor(:id))
  end

  defp describe({:permission, permission}), do: "permissão #{permission}"
  defp describe(:public), do: "pública"
  defp describe({:own, nil}), do: "próprio ator"
  defp describe({:own, via}), do: "do próprio ator (via #{via})"
end

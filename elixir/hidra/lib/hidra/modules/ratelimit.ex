defmodule Hidra.Modules.Ratelimit do
  @moduledoc """
  Módulo `ratelimit` do Hidra: limite de chamadas por action com o `ash_rate_limiter` (Hammer por
  baixo). Com o accounts, as actions de autenticação nascem limitadas e a regra
  `ratelimit/auth-limited` cobra isso; os geradores aceitam `--rate-limit 30/min`. Implementa
  `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier
  alias Hidra.Rule
  alias Spark.Dsl.Extension

  # Actions de autenticação que recebem tentativas de fora (força bruta, abuso de envio).
  @auth_actions [
    :sign_in_with_password,
    :register_with_password,
    :request_password_reset_token,
    :request_magic_link
  ]

  @rules [
    %Rule{
      id: "ratelimit/auth-limited",
      mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Ratelimit`)",
      origin: "Login sem limite aceita força bruta de senha e abuso do envio de email",
      refs: ["ash_rate_limiter/README.md"],
      message: "Action de autenticação sem limite de chamadas.",
      why:
        "Login, cadastro e pedido de troca de senha recebem tentativas de fora: sem limite, um " <>
          "script testa senhas sem parar ou dispara emails em massa pela conta de alguém.",
      fix:
        "No resource da conta, acrescente a extensão `AshRateLimiter` e a action no bloco " <>
          "`rate_limit` (`mix hidra.ratelimit.install --yes` faz isso), com a chave por email e IP.",
      bad: """
      authentication do
        strategies do
          password :password do
            identity_field :email
          end
        end
      end
      """,
      good: """
      rate_limit do
        backend MeuApp.Hammer
        action :sign_in_with_password, limit: 10, per: :timer.minutes(1), key: &Hidra.RateLimit.auth_key/2
      end
      """
    }
  ]

  @impl true
  def name, do: :ratelimit

  @impl true
  def requires, do: []

  @impl true
  def description, do: "limite de chamadas por action (ash_rate_limiter), login protegido"

  @impl true
  def rules, do: @rules

  @doc "Actions de autenticação que a regra `ratelimit/auth-limited` cobra, quando existem."
  @spec auth_actions() :: [atom()]
  def auth_actions, do: @auth_actions

  @impl true
  def verify_domain(dsl) do
    for resource <- Verifier.resources(dsl),
        AshAuthentication in Spark.extensions(resource),
        action <- unlimited(resource) do
      Verifier.error(
        "ratelimit/auth-limited",
        dsl,
        "#{inspect(resource)}.#{action} não tem limite de chamadas",
        [:resources]
      )
    end
  end

  defp unlimited(resource) do
    limited = resource |> Extension.get_entities([:rate_limit]) |> Enum.map(& &1.action)

    for name <- @auth_actions,
        action = Info.action(resource, name),
        action != nil,
        name not in limited and not inline_limit?(action),
        do: name
  end

  defp inline_limit?(action) do
    Enum.any?(
      Map.get(action, :changes, []) ++ Map.get(action, :preparations, []),
      fn
        %{change: {AshRateLimiter.Change, _}} -> true
        %{preparation: {AshRateLimiter.Preparation, _}} -> true
        _other -> false
      end
    )
  end
end

defmodule Hidra.RateLimit do
  @moduledoc """
  Apoio ao módulo `ratelimit` (`ash_rate_limiter`): a chave das actions de autenticação e a
  detecção do erro de limite estourado.

      rate_limit do
        backend MeuApp.Hammer
        action :sign_in_with_password, limit: 10, per: :timer.minutes(1), key: &Hidra.RateLimit.auth_key/2
      end

  A chave junta o resource, a action, o email da entrada e o IP do cliente (posto no contexto do
  Ash por `Hidra.Plug.ClientIp`): tentativas seguidas contra a mesma conta, do mesmo lugar, são
  barradas, sem barrar outra conta nem outro lugar.
  """

  @limit_exceeded AshRateLimiter.LimitExceeded

  @doc "Chave do limite das actions de autenticação: resource, action, email e IP."
  @spec auth_key(struct(), term()) :: String.t()
  def auth_key(subject, _context) do
    Enum.join(
      [inspect(subject.resource), subject.action.name, email(subject), ip(subject)],
      ":"
    )
  end

  @doc "Se o erro (ou um erro dentro dele) é o de limite estourado do `ash_rate_limiter`."
  @spec limited?(term()) :: boolean()
  def limited?(%{__struct__: @limit_exceeded}), do: true
  def limited?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &limited?/1)
  def limited?(%{caused_by: cause}), do: limited?(cause)
  def limited?(list) when is_list(list), do: Enum.any?(list, &limited?/1)
  def limited?(_other), do: false

  @doc """
  `limit` e `per` (em milissegundos) a partir de `"30/min"` (também `s`, `h` e `dia`), para os
  geradores.
  """
  @spec parse(String.t()) :: {:ok, pos_integer(), pos_integer()} | :error
  def parse(text) do
    with [count, unit] <- String.split(text, "/", parts: 2),
         {limit, ""} when limit > 0 <- Integer.parse(String.trim(count)),
         {:ok, per} <- period(String.trim(unit)) do
      {:ok, limit, per}
    else
      _ -> :error
    end
  end

  defp period(unit) when unit in ["s", "seg"], do: {:ok, 1_000}
  defp period("min"), do: {:ok, 60_000}
  defp period("h"), do: {:ok, 3_600_000}
  defp period("dia"), do: {:ok, 86_400_000}
  defp period(_unit), do: :error

  defp email(subject) do
    value = argument(subject, :email) || attribute(subject, :email)
    if value, do: value |> to_string() |> String.downcase(), else: "-"
  end

  defp argument(%{arguments: arguments}, name) when is_map(arguments),
    do: Map.get(arguments, name)

  defp argument(_subject, _name), do: nil

  defp attribute(%Ash.Changeset{} = changeset, name),
    do: Ash.Changeset.get_attribute(changeset, name)

  defp attribute(_subject, _name), do: nil

  defp ip(%{context: context}) when is_map(context), do: Map.get(context, :ip_address) || "-"
  defp ip(_subject), do: "-"
end

defmodule Hidra.Domain.Verifiers.ExplicitPublicFields do
  @moduledoc """
  Regra `api/explicit-public-fields`: atributos com nome de segredo (senha, hash, token,
  chave) não são `public? true`.

  A lista padrão está em `default_names/0` e nos sufixos `_token`, `_secret` e `_password`.
  `config :hidra, :secret_fields, [:nome]` acrescenta nomes; não existe lista de exceções.
  Documentação: `ash/documentation/topics/security/sensitive-data.md`.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @default_names ~w(password hashed_password password_hash encrypted_password token api_key
                    secret secret_key private_key access_token refresh_token otp_secret
                    totp_secret)a
  @suffixes ~w(_token _secret _password)

  @doc "Nomes de atributo tratados como segredo, além dos sufixos."
  @spec default_names() :: [atom()]
  def default_names, do: @default_names

  @impl true
  def verify(dsl) do
    names = MapSet.new(@default_names ++ Application.get_env(:hidra, :secret_fields, []))

    dsl
    |> Verifier.resources()
    |> Enum.flat_map(fn resource ->
      resource
      |> Info.public_attributes()
      |> Enum.filter(&secret?(&1.name, names))
      |> Enum.map(fn attribute ->
        Verifier.error(
          "api/explicit-public-fields",
          dsl,
          "#{inspect(resource)}.#{attribute.name} é público",
          [:attributes, attribute.name],
          Verifier.anno(attribute)
        )
      end)
    end)
    |> Verifier.result()
  end

  defp secret?(name, names) do
    text = Atom.to_string(name)
    MapSet.member?(names, name) or Enum.any?(@suffixes, &String.ends_with?(text, &1))
  end
end

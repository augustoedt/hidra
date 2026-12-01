defmodule Hidra.Credo.StructFile do
  @moduledoc """
  O que as regras `struct/*` precisam saber de um arquivo: se é código de negócio do app
  (`lib/<app>/...`, fora da web), o caminho do teste espelhado (`test/<app>/...`) e de qual tipo é
  o módulo.
  """

  alias Hidra.Credo.WebFile

  @doc """
  Código de negócio de um app Ash: `lib/<app>/**/*.ex` (a pasta do app do `mix.exs`), fora da web,
  num projeto com `ash_domains` no `config/config.exs` (biblioteca não é app e fica de fora).
  """
  @spec business?(String.t()) :: boolean()
  def business?(filename) do
    path = normalize(filename)

    case Regex.run(~r{(?:^|/)lib/([^/]+)/.+\.ex$}, path) do
      [_, dir] ->
        not WebFile.web?(path) and own_app?(root(path), dir) and ash_app?(root(path))

      _ ->
        false
    end
  end

  # A pasta `lib/<dir>/` é a do próprio app (`app: :<dir>` no `mix.exs`): biblioteca com módulos
  # de outro nome (o Hidra, `lib/mix/`) fica de fora.
  defp own_app?(root, dir) do
    mix = Path.join(root, "mix.exs")
    File.regular?(mix) and File.read!(mix) =~ ~r/app:\s*:#{Regex.escape(dir)}\b/
  end

  @doc "Se o projeto em `root` é um app Ash (`ash_domains` no `config/config.exs`)."
  @spec ash_app?(String.t()) :: boolean()
  def ash_app?(root) do
    config = Path.join(root, "config/config.exs")
    File.regular?(config) and File.read!(config) =~ "ash_domains"
  end

  @doc "Teste do mesmo caminho: `lib/app/dominio/x.ex` → `test/app/dominio/x_test.exs`."
  @spec test_path(String.t()) :: String.t()
  def test_path(filename) do
    filename
    |> normalize()
    |> String.replace(~r{(^|/)lib/}, "\\1test/", global: false)
    |> String.replace_suffix(".ex", "_test.exs")
  end

  @doc "Raiz do projeto (a pasta acima de `lib/`)."
  @spec root(String.t()) :: String.t()
  def root(filename) do
    case String.split(normalize(filename), ~r{(^|/)lib/}, parts: 2) do
      [root, _rest] -> root
      _ -> "."
    end
    |> then(&if(&1 == "", do: ".", else: &1))
  end

  @doc "Nome do primeiro módulo definido no arquivo, ou `nil`."
  @spec module(String.t()) :: String.t() | nil
  def module(source) do
    case Regex.run(~r/defmodule\s+([A-Z][\w.]*)/, source) do
      [_, module] -> module
      _ -> nil
    end
  end

  @doc "Se o arquivo define um resource Ash (`use Ash.Resource` ou `use Hidra.Resource`)."
  @spec resource?(String.t()) :: boolean()
  def resource?(source), do: Regex.match?(~r/use\s+(Ash|Hidra)\.Resource\b/, source)

  @doc "Linha (1-based) da primeira ocorrência do padrão, ou 1."
  @spec line(String.t(), Regex.t()) :: pos_integer()
  def line(source, regex) do
    source
    |> String.split("\n")
    |> Enum.find_index(&Regex.match?(regex, &1))
    |> then(&((&1 || 0) + 1))
  end

  defp normalize(filename), do: String.replace(filename, "\\", "/")
end

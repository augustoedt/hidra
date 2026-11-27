defmodule Hidra.Credo.WebFile do
  @moduledoc """
  Decide se um arquivo pertence à camada web do app (`lib/<app>_web/` ou `lib/<app>_web.ex`).

  Testes ficam de fora: eles podem montar dados com Ash direto.
  """

  @web_path ~r{(^|/)lib/[^/]+_web(/|\.ex$)}

  @doc "`true` quando o caminho é de um arquivo da web dentro de `lib/`."
  @spec web?(String.t()) :: boolean()
  def web?(filename) when is_binary(filename) do
    Regex.match?(@web_path, normalize(filename))
  end

  defp normalize(filename), do: String.replace(filename, "\\", "/")
end

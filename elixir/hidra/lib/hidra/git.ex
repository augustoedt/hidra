defmodule Hidra.Git do
  @moduledoc """
  Arquivos alterados desde a branch base, para o `mix hidra.check --changed`.

  Junta o que mudou desde o merge-base com a base, o que está modificado na árvore de trabalho e
  os arquivos novos ainda não rastreados. Os caminhos são relativos ao diretório atual, então o
  mesmo código funciona em `api/` dentro do monorepo.
  """

  @doc """
  Arquivos existentes alterados em relação a `base` (padrão `main`). Sem a base, compara só com
  o `HEAD`. `root` é o diretório onde a existência dos arquivos é conferida (padrão: o atual);
  os testes passam o diretório temporário em vez de mudar o diretório de trabalho da VM.
  """
  @spec changed_files(
          String.t(),
          (String.t(), [String.t()] -> {String.t(), integer()}),
          String.t() | nil
        ) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def changed_files(base \\ "main", git \\ &git/2, root \\ nil) do
    root = root || File.cwd!()

    with {:ok, _} <- run(git, ["rev-parse", "--is-inside-work-tree"]) do
      since =
        case run(git, ["merge-base", "HEAD", base]) do
          {:ok, sha} -> String.trim(sha)
          {:error, _} -> "HEAD"
        end

      lists = [
        run(git, ["diff", "--name-only", "--relative", since]),
        run(git, ["diff", "--name-only", "--relative", "--cached"]),
        run(git, ["ls-files", "--others", "--exclude-standard"])
      ]

      files =
        lists
        |> Enum.flat_map(fn
          {:ok, out} -> String.split(out, "\n", trim: true)
          {:error, _} -> []
        end)
        |> Enum.uniq()
        |> Enum.filter(&File.regular?(Path.join(root, &1)))
        |> Enum.sort()

      {:ok, files}
    end
  end

  defp run(git, args) do
    case git.("git", args) do
      {out, 0} -> {:ok, out}
      {out, _status} -> {:error, out}
    end
  end

  defp git(cmd, args), do: System.cmd(cmd, args, stderr_to_stdout: true)
end

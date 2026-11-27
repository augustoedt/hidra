defmodule Hidra.Credo.Check.NoSilentDisableTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.NoSilentDisable

  test "acusa disable sem ADR" do
    """
    defmodule MeuApp.X do
      # credo:disable-for-next-line Credo.Check.Refactor.Nesting
      def x, do: :ok
    end
    """
    |> to_source_file("lib/meu_app/x.ex")
    |> run_check(NoSilentDisable)
    |> assert_issue(fn issue ->
      assert issue.line_no == 2
      assert issue.trigger == "# credo:disable-for-next-line Credo.Check.Refactor.Nesting"
    end)
  end

  test "permite disable com ADR na mesma linha" do
    """
    defmodule MeuApp.X do
      # credo:disable-for-next-line Credo.Check.Refactor.Nesting ADR-0004
      def x, do: :ok
    end
    """
    |> to_source_file("lib/meu_app/x.ex")
    |> run_check(NoSilentDisable)
    |> refute_issues()
  end

  test "scan acha disable-for-this-file em qualquer arquivo" do
    assert [{1, "# credo:disable-for-this-file"}] =
             NoSilentDisable.scan("# credo:disable-for-this-file\ndefmodule A, do: nil\n")
  end

  test "scan ignora texto que só menciona credo" do
    assert [] == NoSilentDisable.scan(~s|@doc "veja credo:disable no ADR"\n|)
  end
end

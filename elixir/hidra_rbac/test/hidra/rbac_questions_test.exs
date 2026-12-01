defmodule Hidra.RbacQuestionsTest do
  use ExUnit.Case, async: true

  alias Hidra.Modules.Rbac

  test "todo efeito das perguntas do módulo existe nos geradores" do
    assert Hidra.Questions.problems(Rbac.questions()) == []
  end
end

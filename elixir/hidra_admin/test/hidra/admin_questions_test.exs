defmodule Hidra.AdminQuestionsTest do
  use ExUnit.Case, async: true

  alias Hidra.Modules.Admin

  test "todo efeito das perguntas do módulo existe nos geradores" do
    assert Hidra.Questions.problems(Admin.questions()) == []
  end
end

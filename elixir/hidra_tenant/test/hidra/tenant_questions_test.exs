defmodule Hidra.TenantQuestionsTest do
  use ExUnit.Case, async: true

  alias Hidra.Modules.Tenant

  test "todo efeito das perguntas do módulo existe nos geradores" do
    assert Hidra.Questions.problems(Tenant.questions()) == []
  end
end

defmodule HidraNew.QuestionsTest do
  use ExUnit.Case, async: true

  alias HidraNew.Questions

  test "toda resposta liga um módulo, realm ou auth que o hidra.new aceita" do
    ids = MapSet.new(Questions.list(), & &1.id)

    for question <- Questions.list(), answer <- question.answers do
      effect = answer.effect
      opts = HidraNew.options("x", with: Enum.join(Map.get(effect, :with, ["accounts"]), ","))
      assert HidraNew.validate(opts) == :ok, "#{question.id}/#{answer.value}"

      for {id, _value} <- question.when || %{}, do: assert(MapSet.member?(ids, id))
      if realms = effect[:realms], do: assert(realms =~ ~r/^[a-z_,]+$/)
      if auth = effect[:auth], do: assert(String.split(auth, ",") -- ~w(password google) == [])
    end
  end

  test "as respostas viram as opções do hidra.new, seguindo as condições" do
    answers = %{
      "login" => "sim",
      "permissions" => "sim",
      "product_accounts" => "nao",
      "auth" => "os_dois",
      "admin" => "sim",
      "api" => "nao",
      "tenant" => "sim",
      "units" => "sim",
      "audit" => "nao"
    }

    assert %{
             with: ["accounts", "rbac", "admin", "tenant"],
             realms: "backoffice",
             auth: "password,google",
             after: ["mix hidra.tenant.install --units --yes"]
           } = Questions.options(answers)

    # Sem login, as perguntas que dependem dele não valem.
    assert Questions.options(%{"login" => "nao", "permissions" => "sim"}).with == []
  end

  test "mix hidra.new --questions imprime o catálogo em JSON" do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    Mix.Tasks.Hidra.New.run(["--questions"])
    assert_received {:mix_shell, :info, [json]}
    assert %{"questions" => [_ | _]} = JSON.decode!(json)
  end
end

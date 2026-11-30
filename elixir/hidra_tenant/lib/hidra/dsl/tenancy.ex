defmodule Hidra.Dsl.Tenancy do
  @moduledoc """
  Declaração de resource global num projeto com o módulo tenant (ADR 0022).

  Resource de tenant usa a multitenancy do próprio Ash (`multitenancy strategy :attribute,
  attribute :tenant_id` e `belongs_to :tenant`); esta extensão serve só para o resource global
  dizer por quê, citando um ADR do projeto (`tenant/global-needs-reason`):

      use Ash.Resource, extensions: [Hidra.Dsl.Tenancy]

      tenancy do
        global "ADR-0003: o catálogo de planos é o mesmo para todos os clientes"
      end
  """

  @tenancy %Spark.Dsl.Section{
    name: :tenancy,
    describe: "Por que o resource é global (sem tenant).",
    schema: [
      global: [
        type: :string,
        required: true,
        doc: "Motivo, citando um ADR do projeto (`ADR-0003`)."
      ]
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@tenancy],
    verifiers: [Hidra.Dsl.Tenancy.Verifiers.GlobalNeedsReason]
end

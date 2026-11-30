defmodule Hidra.Dsl.Tenancy do
  @moduledoc """
  Declarações do módulo tenant no resource (ADR 0022): o motivo de um resource global e o de cada
  identity única entre todos os tenants.

  Resource de tenant usa a multitenancy do próprio Ash (`multitenancy strategy :attribute,
  attribute :tenant_id` e `belongs_to :tenant`); esta extensão serve só para o resource global
  dizer por quê, citando um ADR do projeto (`tenant/global-needs-reason`):

      use Ash.Resource, extensions: [Hidra.Dsl.Tenancy]

      tenancy do
        global "ADR-0003: o catálogo de planos é o mesmo para todos os clientes"
      end

  Identity com `all_tenants?: true` num resource de tenant também cita um ADR
  (`tenant/identity-scoped`):

      tenancy do
        all_tenants unique_email: "ADR-0006: uma conta é de um tenant só"
      end
  """

  @tenancy %Spark.Dsl.Section{
    name: :tenancy,
    describe: "Por que o resource é global, ou por que uma identity vale entre todos os tenants.",
    schema: [
      global: [
        type: :string,
        doc: "Motivo do resource global, citando um ADR do projeto (`ADR-0003`)."
      ],
      all_tenants: [
        type: :keyword_list,
        default: [],
        doc:
          "Motivo de cada identity com `all_tenants?: true` (`unique_email: \"ADR-0006: ...\"`)."
      ]
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@tenancy],
    verifiers: [Hidra.Dsl.Tenancy.Verifiers.GlobalNeedsReason]
end

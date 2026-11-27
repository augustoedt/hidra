defmodule Hidra.Dsl.Permissions.Action do
  @moduledoc "Linha `action <actions>, <permissão>` do bloco `permissions`."
  defstruct [:actions, :permission, :__spark_metadata__]

  @type t :: %__MODULE__{actions: [atom()], permission: atom()}
end

defmodule Hidra.Dsl.Permissions.Public do
  @moduledoc "Linha `public <actions>` do bloco `permissions`: actions sem permissão, declaradas."
  defstruct [:actions, :__spark_metadata__]

  @type t :: %__MODULE__{actions: [atom()]}
end

defmodule Hidra.Dsl.Permissions.Internal do
  @moduledoc """
  Linha `internal <actions>` do bloco `permissions`: actions declaradas sem policy gerada. Só
  passam por bypass (o do AshAuthentication no fluxo de login, ou o das permissões reservadas);
  qualquer outra chamada é negada (ADR 0017).
  """
  defstruct [:actions, :__spark_metadata__]

  @type t :: %__MODULE__{actions: [atom()]}
end

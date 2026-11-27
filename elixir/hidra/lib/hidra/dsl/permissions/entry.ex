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

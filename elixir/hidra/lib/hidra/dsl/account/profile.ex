defmodule Hidra.Dsl.Account.Profile do
  @moduledoc "Linha `profile <realm>, <resource>` do bloco `account`."
  defstruct [:realm, :resource, :__spark_metadata__]

  @type t :: %__MODULE__{realm: atom(), resource: module()}
end

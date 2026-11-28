defmodule Hidra.Manifest do
  @moduledoc """
  O estado do projeto para agentes e geradores: o `Ash.Info.Manifest` do app, com `custom.hidra`
  em cada resource e action que usa `Hidra.Dsl.Permissions`.

  Segue o padrão do guia "Code Generation with the Manifest" do Ash
  (`ash/documentation/topics/advanced/code-generation.md`): gerar o manifest, aplicar a
  configuração da extensão no `custom` de cada struct e verificar o resultado. O Hidra gera com
  `include_private_actions?: true`, porque o RBAC cobre também actions privadas.

  Em cada action com bloco `permissions`, `custom.hidra` é `%{permission: p}` ou
  `%{public?: true}`; no resource, `%{realm: r}`.
  """

  alias Ash.Info.Manifest
  alias Hidra.Dsl.Permissions.Info

  @doc "Gera o manifest do app com `custom.hidra`."
  @spec generate(atom()) :: {:ok, Manifest.t()} | {:error, term()}
  def generate(otp_app) do
    with {:ok, manifest} <- Manifest.generate(otp_app: otp_app, include_private_actions?: true) do
      {:ok, annotate(manifest)}
    end
  end

  @doc "Aplica `custom.hidra` a um manifest já gerado."
  @spec annotate(Manifest.t()) :: Manifest.t()
  def annotate(%Manifest{} = manifest) do
    %{
      manifest
      | resources: Enum.map(manifest.resources, &annotate_resource/1),
        entrypoints: Enum.map(manifest.entrypoints, &annotate_entrypoint/1)
    }
  end

  @doc """
  Resumo do projeto para o agente: só o que ele precisa para escolher o que chamar e o que gerar.

  Por resource: módulo, realm, campos (nome, tipo, se aceita nulo, se é gravável), relacionamentos
  e actions (nome, tipo, permissão ou pública, entradas). Fica de fora o catálogo de operadores de
  filtro do manifest, que é a maior parte do JSON completo e não ajuda a decidir nada; para ele,
  `mix hidra.info --full`. `only` filtra pelo nome curto ou completo do resource.
  """
  @spec summary(Manifest.t(), String.t() | nil) :: map()
  def summary(%Manifest{} = manifest, only \\ nil) do
    actions = Enum.group_by(manifest.entrypoints, & &1.resource, & &1.action)

    resources =
      manifest.resources
      |> Enum.filter(&match_resource?(&1, only))
      |> Enum.map(&resource_summary(&1, Map.get(actions, &1.module, [])))

    %{
      "realms" => Application.get_env(:hidra, :realms, []),
      "permission_catalog" => catalog(),
      "unused_permissions" => problems(manifest).unused_permissions,
      "resources" => resources
    }
  end

  defp match_resource?(_resource, nil), do: true

  defp match_resource?(resource, only),
    do: resource.name == only or inspect(resource.module) == only

  defp resource_summary(resource, actions) do
    %{
      "module" => inspect(resource.module),
      "realm" => get_in(resource.custom, [:hidra, :realm]),
      "fields" =>
        resource.fields
        |> Map.values()
        |> Enum.sort_by(& &1.name)
        |> Enum.map(fn f ->
          %{
            "name" => f.name,
            "kind" => f.kind,
            "type" => type_name(f.type),
            "allow_nil" => f.allow_nil?,
            "writable" => f.writable?
          }
        end),
      "relationships" =>
        resource.relationships
        |> Map.values()
        |> Enum.sort_by(& &1.name)
        |> Enum.map(fn r ->
          %{"name" => r.name, "type" => r.type, "destination" => inspect(r.destination)}
        end),
      "actions" => actions |> Enum.sort_by(& &1.name) |> Enum.map(&action_summary/1)
    }
  end

  defp action_summary(action) do
    base = %{
      "name" => action.name,
      "type" => action.type,
      "inputs" =>
        Enum.map(
          action.inputs || [],
          &%{"name" => &1.name, "required" => &1.allow_nil? == false and not &1.has_default?}
        )
    }

    case action.custom[:hidra] do
      %{public?: true} -> Map.put(base, "public", true)
      %{internal?: true} -> Map.put(base, "internal", true)
      %{own?: true, permission: p} -> base |> Map.put("permission", p) |> Map.put("own", true)
      %{own?: true} -> Map.put(base, "own", true)
      %{permission: p} -> Map.put(base, "permission", p)
      nil -> base
    end
  end

  defp type_name(%{name: name}) when is_binary(name), do: name
  defp type_name(%{kind: kind}), do: kind
  defp type_name(_), do: nil

  @doc """
  Mapa JSON do manifest com `custom.hidra`. O `Ash.Info.Manifest.JsonSerializer` não serializa
  o campo `custom`, então o Hidra o acrescenta em cada resource e action, casando pela ordem e
  pelo nome.
  """
  @spec to_json_map(Manifest.t()) :: map()
  def to_json_map(%Manifest{} = manifest) do
    json = Manifest.JsonSerializer.to_map(manifest)

    entrypoints = merge(manifest.entrypoints, json["entrypoints"], fn e -> e.action end, "action")
    resources = merge(manifest.resources, json["resources"], fn r -> r end, nil)

    %{json | "entrypoints" => entrypoints, "resources" => resources}
  end

  defp merge(structs, maps, target, key) do
    Enum.zip_with(structs, maps, fn struct, map ->
      case target.(struct).custom do
        %{hidra: hidra} -> put_hidra(map, key, stringify(hidra), target.(struct).name)
        _ -> map
      end
    end)
  end

  defp put_hidra(map, nil, hidra, name) do
    check_name!(map, name)
    Map.put(map, "custom", %{"hidra" => hidra})
  end

  defp put_hidra(map, key, hidra, name) do
    check_name!(map[key], name)
    Map.update!(map, key, &Map.put(&1, "custom", %{"hidra" => hidra}))
  end

  defp check_name!(map, name) do
    if map["name"] != to_string(name),
      do: raise("manifest fora de ordem: #{inspect(map["name"])} != #{inspect(name)}")
  end

  defp stringify(hidra) do
    Map.new(hidra, fn {k, v} ->
      {to_string(k), if(is_atom(v) and v not in [nil, true, false], do: to_string(v), else: v)}
    end)
  end

  @doc """
  Problemas que só aparecem olhando o projeto inteiro: permissões do catálogo que nenhuma action
  usa. Devolve `%{unused_permissions: [atom]}`.
  """
  @spec problems(Manifest.t()) :: %{unused_permissions: [atom()]}
  def problems(%Manifest{} = manifest) do
    used =
      for %{action: %{custom: %{hidra: %{permission: p}}}} <- manifest.entrypoints,
          into: MapSet.new(),
          do: p

    # As reservadas são usadas pelo bypass gerado, não por uma linha `action`; as de
    # `:web_permissions` só são checadas na web (rota e menu, como `admin_access`).
    skip =
      Hidra.Access.reserved_permissions() ++ Application.get_env(:hidra, :web_permissions, [])

    unused = Enum.reject(catalog(), &(MapSet.member?(used, &1) or &1 in skip))

    %{unused_permissions: unused}
  end

  @doc "Permissões do catálogo configurado em `config :hidra, :permission_catalog`."
  @spec catalog() :: [atom()]
  def catalog do
    case Application.get_env(:hidra, :permission_catalog) do
      nil -> []
      catalog -> catalog.values()
    end
  end

  defp annotate_resource(resource) do
    if permissions?(resource.module) do
      put_custom(resource, %{realm: Info.permissions_realm!(resource.module)})
    else
      resource
    end
  end

  defp annotate_entrypoint(%{resource: resource, action: action} = entrypoint) do
    if permissions?(resource) do
      custom =
        case Info.permission_for(resource, action.name) do
          :public -> %{public?: true}
          :internal -> %{internal?: true}
          :own -> %{own?: true}
          nil -> %{permission: nil}
          permission -> %{permission: permission}
        end
        |> then(&if(Info.own_for(resource, action.name), do: Map.put(&1, :own?, true), else: &1))

      %{entrypoint | action: put_custom(action, custom)}
    else
      entrypoint
    end
  end

  defp put_custom(struct, value), do: %{struct | custom: Map.put(struct.custom, :hidra, value)}

  defp permissions?(resource), do: Hidra.Dsl.Permissions in Spark.extensions(resource)
end

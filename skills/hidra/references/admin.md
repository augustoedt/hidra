# Admin (LiveView)

Com o módulo `admin`, o shell já existe (o `hidra.install` roda o `mix hidra.admin.install`):
sidebar recolhível, drawer no mobile, header, `assets/css/admin.css` com os tokens e `/admin`
protegido pela permissão `admin_access`.

## Telas de um resource

```bash
cd api
mix hidra.gen.admin Dominio.Recurso --pages index,show,form,destroy --nav "Rótulo" --yes
```

Lê a code interface e as permissões do resource (como o `hidra.gen.resource` gera): lista
paginada, detalhe, formulário (`AshPhoenix.Form`) e exclusão com confirmação, cada botão pelo
`can_<define>?(current_scope, ...)`, a rota protegida pela permissão de leitura, o item do menu
e o teste. `--labels campo:Rótulo,...` nomeia os campos. Precisa do projeto compilado: o
resource tem que existir antes (num `hidra.plan`, rode o `hidra.gen.admin` num plano seguinte).

## Além do gerado

Dashboard com métricas reais, gráficos, filtros e tabelas mais ricas entram **dentro** do
`<App>Web.Admin.Components` e do `admin.css` do Hidra, com os mesmos tokens; não crie uma
segunda fundação de componentes ou de tema. As telas chamam a code interface do domain (nunca
`Ash.*` na web) e o `mix hidra.check --format json` passa no fim.

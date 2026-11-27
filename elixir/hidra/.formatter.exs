# Used by "mix format"
# A DSL do Hidra sem parênteses, aqui e nos projetos que fazem `import_deps: [:hidra]`.
locals_without_parens = [
  realm: 1,
  action: 2,
  public: 1,
  internal: 1,
  own: 1,
  own: 2,
  role_resource: 1,
  default_role: 1,
  profile: 2
]

[
  import_deps: [:ash, :ash_json_api, :spark],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"],
  locals_without_parens: locals_without_parens,
  export: [locals_without_parens: locals_without_parens]
]

%{
  configs: [
    %{
      name: "default",
      files: %{included: ["lib/", "test/"]},
      plugins: [{Hidra.Credo, []}]
    }
  ]
}

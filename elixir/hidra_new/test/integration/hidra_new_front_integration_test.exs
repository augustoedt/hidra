defmodule HidraNew.FrontIntegrationTest do
  @moduledoc """
  Fase 5, parte 5 (ADR 0025): `mix hidra.new` com o front, os dois modos rodando como em produção
  contra o backend de verdade, e o Playwright no navegador.

    * `bff` (gerado pelo `hidra.new`, base shadcn): o servidor do adapter-bun; os testes de ponta a
      ponta gerados (sem sessão vai ao login, senha errada, login, painel e logout).
    * `public` (`hidra.gen.web --mode public --ui daisyui`): build estático servido à parte, a API
      em outra origem (CORS); os mesmos testes gerados e uma página deste cenário que cria um post
      pelo RPC HTTP e lista pelo canal do socket, com o token do login.

      mix test --include docker test/integration/hidra_new_front_integration_test.exs

  Precisa do Docker, do Bun e dos archives `igniter_new` e `phx_new`. Derruba os servidores, o
  container e o volume ao terminar.
  """

  use ExUnit.Case, async: false

  @moduletag :docker
  @moduletag timeout: 3_600_000

  @hidra Path.expand("../../../hidra", __DIR__)
  @root Path.expand("../../tmp/integration_front/meu_app", __DIR__)
  @db_port "55496"
  @api_port "4418"
  @bff_port "4173"
  @public_port "4174"

  # Página só deste cenário: cria pelo RPC HTTP e lista pelo canal do socket (token do login).
  @posts_page ~S"""
  <script lang="ts">
  	import { onMount } from 'svelte';
  	import { createPost, listPostsChannel } from '#lib/ash/ash_rpc.js';
  	import { rpc } from '#lib/rpc.js';
  	import { rpcChannel } from '#lib/socket.js';

  	let posts = $state<{ id: string; title: string }[]>([]);
  	let title = $state('');
  	let via = $state('carregando');

  	async function load() {
  		const channel = await rpcChannel();
  		void listPostsChannel({
  			channel,
  			fields: ['id', 'title'],
  			resultHandler: (result) => {
  				posts = result.success ? result.data : [];
  				via = result.success ? 'canal' : 'erro no canal';
  			}
  		});
  	}

  	async function create(event: SubmitEvent) {
  		event.preventDefault();
  		await createPost({ input: { title }, fields: ['id'], ...(await rpc()) });
  		title = '';
  		await load();
  	}

  	onMount(load);
  </script>

  <h1>Posts</h1>
  <p>via {via}</p>
  <form onsubmit={create}>
  	<input aria-label="Título" bind:value={title} required />
  	<button type="submit">Criar</button>
  </form>
  <ul>
  	{#each posts as post (post.id)}
  		<li>{post.title}</li>
  	{/each}
  </ul>
  """

  @posts_e2e ~S"""
  import { expect, test } from '@playwright/test';

  test('post criado pelo RPC HTTP aparece na lista que veio pelo canal do socket', async ({ page }) => {
  	await page.goto('/login');
  	await page.getByLabel('Email').fill(process.env.E2E_EMAIL ?? '');
  	await page.getByLabel('Senha').fill(process.env.E2E_PASSWORD ?? '');
  	await page.getByRole('button', { name: 'Entrar' }).click();
  	await expect(page.getByRole('heading', { name: 'Painel' })).toBeVisible();

  	await page.goto('/posts');
  	await expect(page.getByText('via canal')).toBeVisible();
  	await page.getByLabel('Título').fill('Post pelo canal');
  	await page.getByRole('button', { name: 'Criar' }).click();
  	await expect(page.getByRole('listitem').filter({ hasText: 'Post pelo canal' })).toBeVisible();
  });

  test('logout feito fora deste app fecha o canal e o app volta sozinho ao login', async ({ page }) => {
  	await page.goto('/login');
  	await page.getByLabel('Email').fill(process.env.E2E_EMAIL ?? '');
  	await page.getByLabel('Senha').fill(process.env.E2E_PASSWORD ?? '');
  	await page.getByRole('button', { name: 'Entrar' }).click();
  	await expect(page.getByRole('heading', { name: 'Painel' })).toBeVisible();
  	await page.goto('/posts');
  	await expect(page.getByText('via canal')).toBeVisible();

  	// Como um logout em outra aba: revoga o token direto na API, sem passar pelo app.
  	const status = await page.evaluate(async (api) => {
  		const token = localStorage.getItem('hidra_token') ?? '';
  		const response = await fetch(`${api}/api/session`, {
  			method: 'DELETE',
  			headers: { authorization: `Bearer ${token}` }
  		});
  		return response.status;
  	}, process.env.E2E_API_URL ?? '');
  	expect(status).toBe(204);

  	// O servidor fecha o socket; a API recusa o token; o app apaga o token e volta ao login.
  	await expect(page).toHaveURL(/\/login$/, { timeout: 15_000 });
  	expect(await page.evaluate(() => localStorage.getItem('hidra_token'))).toBeNull();
  });
  """

  setup_all do
    File.rm_rf!(Path.dirname(@root))
    File.mkdir_p!(Path.dirname(@root))
    pids = Path.join(Path.dirname(@root), "pids")

    on_exit(fn ->
      if File.exists?(pids),
        do: System.cmd("sh", ["-c", "kill $(cat #{pids}) 2>/dev/null; true"])

      System.cmd("docker", ["compose", "down", "-v"], cd: @root, stderr_to_stdout: true)
    end)

    {out, status} =
      System.cmd(
        "mix",
        ~w(hidra.new #{@root} --hidra-path #{@hidra} --db-port #{@db_port}
           --with accounts,rbac,admin,api,typescript,ratelimit,storage),
        cd: Path.expand("../..", __DIR__),
        stderr_to_stdout: true
      )

    if status == 0, do: prepare(pids)
    %{out: out, status: status}
  end

  test "hidra.new gera o web/ em bff (shadcn) e termina passando no hidra.check", %{
    out: out,
    status: status
  } do
    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()

    assert "front (hidra.gen.web)" in result["steps"]
    assert result["front"]["mode"] == "bff"
    assert File.exists?(Path.join(@root, "web/components.json"))
    assert File.exists?(Path.join(@root, "web/src/lib/server/ash/ash_rpc.ts"))
  end

  test "bff: os testes de ponta a ponta gerados passam no navegador" do
    {out, status} = e2e("web", @bff_port)
    assert status == 0, out
    assert out =~ ~r/3 passed/, out
  end

  test "public: os testes gerados e a action pelo canal do socket passam no navegador" do
    {out, status} = e2e("web-public", @public_port)
    assert status == 0, out
    assert out =~ ~r/5 passed/, out
    refute out =~ ~r/failed/, out
  end

  test "ratelimit: pela API, a 11ª tentativa de login errada seguida responde 429" do
    statuses =
      for _ <- 1..11 do
        {code, 0} =
          System.cmd("curl", [
            "-s",
            "-o",
            "/dev/null",
            "-w",
            "%{http_code}",
            "-H",
            "content-type: application/json",
            "-d",
            ~s({"user":{"email":"abuso@exemplo.test","password":"errada-123456"}}),
            "http://localhost:#{@api_port}/api/auth/user/password/sign_in"
          ])

        code
      end

    assert Enum.take(statuses, 10) |> Enum.uniq() == ["401"], inspect(statuses)
    assert List.last(statuses) == "429", inspect(statuses)
  end

  test "banco fora: GET /api/session responde 503 (não 401) e o mesmo token volta a valer" do
    [email, password] = dev_owner()
    token = sign_in(email, password)
    assert session_status(token) == "200"

    {_, 0} = System.cmd("docker", ~w(compose stop postgres), cd: @root, stderr_to_stdout: true)

    try do
      # Sem banco, não dá para conferir o token: o cliente não pode apagar a credencial (503).
      assert session_status(token) == "503"
    after
      {_, 0} = System.cmd("docker", ~w(compose start postgres), cd: @root, stderr_to_stdout: true)
    end

    assert Enum.any?(1..30, fn _ ->
             Process.sleep(1_000)
             session_status(token) == "200"
           end)
  end

  defp sign_in(email, password) do
    {body, 0} =
      System.cmd("curl", [
        "-s",
        "-H",
        "content-type: application/json",
        "-d",
        JSON.encode!(%{user: %{email: email, password: password}}),
        "http://localhost:#{@api_port}/api/auth/user/password/sign_in"
      ])

    JSON.decode!(body)["token"]
  end

  defp session_status(token) do
    {code, 0} =
      System.cmd("curl", [
        "-s",
        "-o",
        "/dev/null",
        "-m",
        "30",
        "-w",
        "%{http_code}",
        "-H",
        "authorization: Bearer #{token}",
        "http://localhost:#{@api_port}/api/session"
      ])

    code
  end

  # Anexa como a conta de dono (Postgres, serviço Disk do dev), imprime a URL, e remove quando pedido.
  @storage ~S"""
  require Ash.Query
  system = Hidra.Access.system_actor()
  {:ok, dono} = Hidra.Access.load_role(Ash.read_one!(Ash.Query.filter(MeuApp.Accounts.User, email == "dono@exemplo.test"), actor: system))

  case System.argv() do
    ["anexar"] ->
      post = MeuApp.Blog.Post |> Ash.Changeset.for_create(:create, %{title: "Com capa"}, actor: dono) |> Ash.create!()
      post = post |> Ash.Changeset.for_update(:attach_capa, %{io: "conteudo da capa", filename: "capa.txt", content_type: "text/plain"}, actor: dono) |> Ash.update!()
      IO.puts("POST=" <> post.id)
      IO.puts("URL=" <> Ash.load!(post, :capa_url, actor: dono).capa_url)

    ["remover", id] ->
      post = Ash.get!(MeuApp.Blog.Post, id, actor: dono)
      post |> Ash.Changeset.for_update(:purge_capa, %{}, actor: dono) |> Ash.update!()
      IO.puts("REMOVIDO")
  end
  """

  test "storage: anexa no Postgres com Disk, baixa pela rota /storage e remove" do
    api = Path.join(@root, "api")
    File.write!(Path.join(api, "storage_flow.exs"), @storage)

    {out, 0} = run("mix", ["run", "storage_flow.exs", "anexar"], api)
    [_, id] = Regex.run(~r/POST=(\S+)/, out)
    [_, path] = Regex.run(~r/URL=(\S+)/, out)

    {body, 0} = System.cmd("curl", ["-s", "http://localhost:#{@api_port}#{path}"])
    assert body == "conteudo da capa"

    {out, 0} = run("mix", ["run", "storage_flow.exs", "remover", id], api)
    assert out =~ "REMOVIDO"

    {code, 0} =
      System.cmd("curl", [
        "-s",
        "-o",
        "/dev/null",
        "-w",
        "%{http_code}",
        "http://localhost:#{@api_port}#{path}"
      ])

    assert code == "404"
  end

  # Resource com RPC, o segundo front (public), os servidores e o navegador do Playwright.
  defp prepare(pids) do
    api = Path.join(@root, "api")

    for args <- [
          ~w(hidra.gen.resource Blog.Post --attrs title:string:required --api --rpc --yes),
          ~w(hidra.gen.attachment Blog.Post capa --yes),
          ~w(ash.codegen add_posts),
          ~w(ash.migrate),
          ~w(hidra.gen.web --path ../web-public --mode public --ui daisyui --yes),
          ~w(ash_typescript.codegen)
        ],
        do: {_, 0} = run("mix", args, api)

    # O codegen escreve no front do bff; o public recebe uma cópia em src/lib/ash/.
    File.mkdir_p!(Path.join(@root, "web-public/src/lib/ash"))

    for file <- ~w(ash_rpc.ts ash_types.ts ash_zod.ts),
        do:
          File.cp!(
            Path.join(@root, "web/src/lib/server/ash/#{file}"),
            Path.join(@root, "web-public/src/lib/ash/#{file}")
          )

    File.write!(
      Path.join(api, "config/dev.exs"),
      File.read!(Path.join(api, "config/dev.exs")) <>
        "\nconfig :hidra, cors_origins: [\"http://localhost:#{@public_port}\"]\n"
    )

    public = Path.join(@root, "web-public")
    File.mkdir_p!(Path.join(public, "src/routes/(app)/posts"))
    File.write!(Path.join(public, "src/routes/(app)/posts/+page.svelte"), @posts_page)
    File.write!(Path.join(public, "e2e/posts.e2e.ts"), @posts_e2e)

    api_url = "http://localhost:#{@api_port}"
    {_, 0} = run("bun", ~w(run build), Path.join(@root, "web"))
    {_, 0} = run("bun", ~w(run build), public, [{"API_URL", api_url}])
    {_, 0} = run("bunx", ~w(playwright install chromium), public)

    background(pids, "mix phx.server", api, "PORT=#{@api_port}")
    wait("#{api_url}/api/session")

    background(
      pids,
      "bun build/index.js",
      Path.join(@root, "web"),
      "PORT=#{@bff_port} ORIGIN=http://localhost:#{@bff_port} API_URL=#{api_url}"
    )

    background(pids, "bun run preview --port #{@public_port} --strictPort", public, "")
    wait("http://localhost:#{@bff_port}/login")
    wait("http://localhost:#{@public_port}/login")
  end

  # Email e senha da conta de dono de dev, do seeds.exs gerado.
  defp dev_owner do
    seeds = File.read!(Path.join(@root, "api/priv/repo/seeds.exs"))
    Regex.run(~r/dev_owner\("([^"]+)", "([^"]+)"\)/, seeds, capture: :all_but_first)
  end

  defp e2e(dir, port) do
    [email, password] = dev_owner()

    run("bunx", ~w(playwright test --reporter=line), Path.join(@root, dir), [
      {"E2E_BASE_URL", "http://localhost:#{port}"},
      {"E2E_EMAIL", email},
      {"E2E_PASSWORD", password},
      {"E2E_API_URL", "http://localhost:#{@api_port}"}
    ])
  end

  # O grupo inteiro vai para o log e para o fundo (sem segurar a saída do `sh`, que o
  # `System.cmd` espera fechar), e o `exec` deixa o PID guardado ser o do próprio servidor.
  defp background(pids, command, cd, env) do
    {pid, 0} =
      System.cmd(
        "sh",
        [
          "-c",
          "(cd #{cd} && exec env #{env} #{command}) > #{cd}/server.log 2>&1 < /dev/null & echo $!"
        ]
      )

    File.write!(pids, String.trim(pid) <> " ", [:append])
  end

  defp wait(url, tries \\ 90) do
    case System.cmd("curl", ["-s", "-o", "/dev/null", "-w", "%{http_code}", url]) do
      {code, 0} when code in ["200", "401"] ->
        :ok

      _ when tries > 0 ->
        Process.sleep(2_000)
        wait(url, tries - 1)

      other ->
        flunk("#{url} não respondeu: #{inspect(other)}")
    end
  end

  defp run(command, args, cd, env \\ []),
    do: System.cmd(command, args, cd: cd, env: env, stderr_to_stdout: true)
end

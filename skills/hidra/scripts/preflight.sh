#!/usr/bin/env bash
# preflight.sh [--install] [--front]
#
# Confere o que o `mix hidra.new` precisa e imprime uma linha JSON:
#   {"ok":true|false,"missing":[...],"installed":[...],"db_port":5432,"api_port":4000,
#    "web_port":5173,"notes":[...]}
#
# --install  instala os archives que faltam (phx_new, igniter_new e hidra_new).
# --front    exige o Bun (o front web/ precisa dele).
#
# Não instala Elixir, Docker nem Bun: só diz o que falta e como resolver.
set -uo pipefail

INSTALL=false
FRONT=false
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=true ;;
    --front) FRONT=true ;;
  esac
done

missing=()
installed=()
notes=()

json_list() {
  local first=true
  printf '['
  for item in "$@"; do
    $first || printf ','
    first=false
    printf '"%s"' "${item//\"/\\\"}"
  done
  printf ']'
}

# Elixir 1.18+ (o módulo JSON nativo).
if command -v elixir >/dev/null 2>&1; then
  version="$(elixir --version 2>/dev/null | grep -oE 'Elixir [0-9]+\.[0-9]+' | awk '{print $2}')"
  major="${version%%.*}"
  minor="${version#*.}"
  if [[ -z "$version" ]] || (( major < 1 || (major == 1 && minor < 18) )); then
    missing+=("elixir>=1.18 (encontrado: ${version:-?}); instale pelo asdf ou mise")
  fi
else
  missing+=("elixir>=1.18; instale pelo asdf ou mise")
fi

# Docker rodando (o Postgres do projeto).
if ! command -v docker >/dev/null 2>&1; then
  missing+=("docker; instale o Docker Desktop ou o OrbStack")
elif ! docker info >/dev/null 2>&1; then
  missing+=("docker rodando; abra o Docker Desktop ou o OrbStack")
fi

# Bun (o front).
if $FRONT && ! command -v bun >/dev/null 2>&1; then
  missing+=("bun; curl -fsSL https://bun.sh/install | bash (ou use --front-mode none)")
fi

# Archives do Mix.
if command -v mix >/dev/null 2>&1; then
  archives="$(mix archive 2>/dev/null)"
  for archive in phx_new igniter_new hidra_new; do
    if ! grep -q "\* ${archive}-" <<<"$archives"; then
      if $INSTALL; then
        case "$archive" in
          hidra_new)
            cmd=(mix archive.install git https://github.com/augustoedt/hidra.git sparse elixir/hidra_new --force) ;;
          *)
            cmd=(mix archive.install hex "$archive" --force) ;;
        esac
        if "${cmd[@]}" >/dev/null 2>&1; then
          installed+=("$archive")
        else
          missing+=("archive $archive (a instalação falhou: rode ${cmd[*]})")
        fi
      else
        missing+=("archive $archive (rode de novo com --install)")
      fi
    fi
  done
fi

# Primeira porta livre a partir da padrão: Postgres, API (Phoenix) e front (Vite).
free_port() {
  local port="$1"
  while lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; do port=$((port + 1)); done
  echo "$port"
}

db_port="$(free_port 5432)"
api_port="$(free_port 4000)"
web_port="$(free_port 5173)"
(( db_port == 5432 )) || notes+=("a 5432 está ocupada: use --db-port $db_port no hidra.new")
(( api_port == 4000 )) || notes+=("a 4000 está ocupada: suba a API com PORT=$api_port e use API_URL=http://localhost:$api_port no web/.env")
(( web_port == 5173 )) || notes+=("a 5173 está ocupada: suba o front com bun run dev --port $web_port (no public, a origem nova entra no cors_origins)")

ok=true
(( ${#missing[@]} == 0 )) || ok=false

printf '{"ok":%s,"missing":%s,"installed":%s,"db_port":%s,"api_port":%s,"web_port":%s,"notes":%s}\n' \
  "$ok" "$(json_list "${missing[@]+"${missing[@]}"}")" \
  "$(json_list "${installed[@]+"${installed[@]}"}")" "$db_port" "$api_port" "$web_port" \
  "$(json_list "${notes[@]+"${notes[@]}"}")"

$ok

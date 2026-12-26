#!/usr/bin/env bash
# Install, build and boot each Node and Go comparison server, then request
# /json and /plaintext (or /) from it. These servers are only ever started by
# hand for a benchmark run, so without this a dependency bump that breaks one
# stays unnoticed until somebody tries to compare against it.
#
# Usage: scripts/check-bench-servers.sh [name-substring]
set -euo pipefail

cd "$(dirname "$0")/.."
only="${1:-}"

# check <dir> <port> <plaintext-path> <command...>
check() {
  local dir="$1" port="$2" text_path="$3"
  shift 3
  echo "::group::${dir}: $*"
  local log
  log="$(mktemp)"
  (cd "$dir" && PORT="$port" exec "$@") >"$log" 2>&1 &
  local pid=$! ok=0
  for _ in $(seq 1 60); do
    if curl -fsS --max-time 2 "http://127.0.0.1:${port}/json" 2>/dev/null | grep -q 'Hello, World!'; then
      ok=1
      break
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
  done
  if [ "$ok" = 1 ]; then
    curl -fsS --max-time 2 "http://127.0.0.1:${port}${text_path}" | grep -q 'Hello, World!' || ok=0
  fi
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  cat "$log"
  echo "::endgroup::"
  if [ "$ok" != 1 ]; then
    echo "::error::${dir} did not serve the expected responses"
    return 1
  fi
  echo "ok: ${dir}"
}

wanted() { [[ -z "$only" || "$1" == *"$only"* ]]; }

npm_flags=(--ignore-scripts --no-audit --no-fund)

for spec in express_server:3006 koa_server:3007; do
  dir="benches/comparison_servers/${spec%%:*}"
  wanted "$dir" || continue
  (cd "$dir" && npm install --no-package-lock "${npm_flags[@]}")
  check "$dir" "${spec##*:}" / node src/server.js
done

dir=benches/comparison_servers/nestjs_server
if wanted "$dir"; then
  (cd "$dir" && npm install --no-package-lock "${npm_flags[@]}" && npm run build)
  check "$dir" 3008 / node dist/main.js
fi

dir=benchmarks/comparison
if wanted "$dir"; then
  (cd "$dir" && npm ci "${npm_flags[@]}")
  check "$dir" 8081 /plaintext node express_bench.js
  check "$dir" 8084 /plaintext node fastify_bench.js
fi

for spec in nestjs_express:8085 nestjs_fastify:8086; do
  dir="benchmarks/comparison/${spec%%:*}"
  wanted "$dir" || continue
  (cd "$dir" && npm ci "${npm_flags[@]}" && npm run build)
  check "$dir" "${spec##*:}" /plaintext node dist/main.js
done

for spec in go_gin:8090 go_fiber:8091; do
  dir="benchmarks/comparison/${spec%%:*}"
  wanted "$dir" || continue
  bin="$(mktemp -d)/server"
  (cd "$dir" && go build -mod=readonly -o "$bin" .)
  check "$dir" "${spec##*:}" /plaintext "$bin"
done

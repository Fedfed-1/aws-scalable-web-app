#!/usr/bin/env bash
# Start the Express app locally and check its public routes without a database.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/source/app"
PORT="${PORT:-3000}"
SERVER_PID=""

cleanup() {
  if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

if ! command -v node >/dev/null 2>&1; then
  echo "node not found" >&2
  exit 1
fi

if [[ ! -d "$APP/node_modules" ]]; then
  (cd "$APP" && npm ci --no-audit --no-fund >/dev/null)
fi

echo "Starting TaskBoard on port $PORT..."
(cd "$APP" && PORT="$PORT" exec node server.js >/tmp/taskboard-smoke.log 2>&1) &
SERVER_PID=$!

for attempt in $(seq 1 30); do
  if curl -fsS -o /dev/null "http://127.0.0.1:$PORT/api/health" 2>/dev/null; then
    break
  fi
  sleep 0.5
done

status() {
  curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT$1"
}

fail=0
for path in / /static/styles.css /api/health /api/info; do
  code="$(status "$path")"
  echo "$path -> $code"
  [[ "$code" == "200" ]] || fail=1
done

body="$(curl -fsS "http://127.0.0.1:$PORT/api/health")"
echo "health body: $body"

if [[ "$fail" -ne 0 ]]; then
  echo "Smoke test failed. Server log:" >&2
  cat /tmp/taskboard-smoke.log >&2
  exit 1
fi

echo "Smoke test passed."

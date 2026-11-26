#!/usr/bin/env bash
# Run every offline check in this repository. No AWS credentials required.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if command -v terraform >/dev/null 2>&1; then
  TF="$(command -v terraform)"
elif [[ -x "$HOME/bin/terraform" ]]; then
  TF="$HOME/bin/terraform"
else
  echo "terraform not found; install Terraform 1.5+ or set TF=/path/to/terraform" >&2
  exit 1
fi

echo "== Terraform formatting =="
(cd "$ROOT/source/terraform" && "$TF" fmt -check -recursive)

echo "== Terraform validation =="
(cd "$ROOT/source/terraform" && "$TF" init -backend=false -input=false >/dev/null && "$TF" validate)

echo "== Shell syntax =="
bash -n "$ROOT/scripts/validate.sh" "$ROOT/scripts/smoke-test.sh"

echo "== Application tests =="
(cd "$ROOT/source/app" && npm ci --no-audit --no-fund >/dev/null && npm run check && npm test)

echo "All offline checks passed."

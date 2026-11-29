#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

copy_if_missing() {
  local src="$1"
  local dest="$2"
  if [ -e "$dest" ]; then
    echo "Keeping existing $dest"
    return
  fi
  cp "$src" "$dest"
  echo "Created $dest from $(basename "$src")"
}

copy_if_missing "$ROOT_DIR/.env.example" "$ROOT_DIR/.env"
copy_if_missing "$ROOT_DIR/src/.env.example" "$ROOT_DIR/src/.env"

echo
echo "Environment files are ready."
echo "Edit .env and src/.env if you need custom ports or passwords."
echo "Do not commit those files."

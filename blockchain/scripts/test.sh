#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

cleanup() {
  local status=$?
  trap - EXIT

  if ! bash scripts/stop-validator.sh; then
    echo "Failed to stop the local test validator during cleanup." >&2
    if [ "$status" -eq 0 ]; then
      status=1
    fi
  fi

  exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export ANCHOR_PROVIDER_URL="${ANCHOR_PROVIDER_URL:-http://127.0.0.1:8899}"
export ANCHOR_WALLET="${ANCHOR_WALLET:-$HOME/.config/solana/traceit-v1-authority.json}"

# Clear an orphaned validator before building or starting a fresh test ledger.
bash scripts/stop-validator.sh
anchor build
bash scripts/start-validator.sh
ts-mocha -p ./tsconfig.json -t 1000000 'tests/**/*.ts'

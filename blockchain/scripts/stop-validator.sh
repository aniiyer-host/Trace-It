#!/usr/bin/env bash
# Stop only the Trace-It local Solana validator.
set -e

LEDGER="/tmp/traceit-test-ledger"
LOCK_DIR="/tmp/traceit-validator-lock"
LOCK_FILE="$LOCK_DIR/lock"

find_validator_pid() {
  ps -eo pid=,comm=,args= | awk -v ledger="$LEDGER" \
    '$2 ~ /^solana-test/ && index($0, "--ledger " ledger) > 0 { print $1; exit }'
}

if [ ! -f "$LOCK_FILE" ]; then
  VALIDATOR_PID=$(find_validator_pid)
  if [ -z "$VALIDATOR_PID" ]; then
    echo "No Trace-It test validator is running."
    exit 0
  fi
  echo "Found an orphaned Trace-It test validator (PID: $VALIDATOR_PID)."
else
  VALIDATOR_PID=$(cat "$LOCK_FILE")
fi

if ! [[ "$VALIDATOR_PID" =~ ^[0-9]+$ ]]; then
  echo "Invalid PID in lock file; refusing to kill any process."
  exit 1
fi

CMDLINE=$(ps -p "$VALIDATOR_PID" -o command= 2>/dev/null || true)
if [ -z "$CMDLINE" ]; then
  VALIDATOR_PID=$(find_validator_pid)
  if [ -z "$VALIDATOR_PID" ]; then
    echo "Validator process is not running; removing stale lock."
    rm -rf "$LOCK_DIR"
    exit 0
  fi
  echo "Found the running validator using its ledger path (PID: $VALIDATOR_PID)."
  CMDLINE=$(ps -p "$VALIDATOR_PID" -o command= 2>/dev/null || true)
fi

if [[ "$CMDLINE" != *"solana-test-validator"* || "$CMDLINE" != *"--ledger $LEDGER"* ]]; then
  echo "PID $VALIDATOR_PID does not match the expected validator and ledger."
  echo "Refusing to stop it."
  exit 1
fi

echo "Stopping Trace-It validator (PID: $VALIDATOR_PID)..."
kill "$VALIDATOR_PID" 2>/dev/null || true

for _ in $(seq 1 20); do
  if ! ps -p "$VALIDATOR_PID" >/dev/null 2>&1; then
    rm -rf "$LOCK_DIR"
    echo "Validator stopped."
    exit 0
  fi
  sleep 0.5
done

CMDLINE=$(ps -p "$VALIDATOR_PID" -o command= 2>/dev/null || true)
if [[ "$CMDLINE" == *"solana-test-validator"* && "$CMDLINE" == *"--ledger $LEDGER"* ]]; then
  echo "Validator did not stop gracefully; forcing termination."
  kill -9 "$VALIDATOR_PID" 2>/dev/null || true
  for _ in $(seq 1 10); do
    if ! ps -p "$VALIDATOR_PID" >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
  done
fi

CMDLINE=$(ps -p "$VALIDATOR_PID" -o command= 2>/dev/null || true)
if [[ "$CMDLINE" == *"solana-test-validator"* && "$CMDLINE" == *"--ledger $LEDGER"* ]]; then
  echo "Validator may still be running; preserving the PID lock."
  exit 1
fi

rm -rf "$LOCK_DIR"
echo "Validator cleanup finished."

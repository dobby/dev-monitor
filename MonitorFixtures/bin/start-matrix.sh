#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

RUN_FOR_SECONDS=""
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: start-matrix.sh [--dry-run] [--run-for SECONDS]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --run-for)
      RUN_FOR_SECONDS="${2:-}"
      if [[ -z "$RUN_FOR_SECONDS" ]]; then
        usage >&2
        exit 1
      fi
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 1
      ;;
  esac
done

declare -a launchers=(
  "$SCRIPT_DIR/launch-java-jar.sh"
  "$SCRIPT_DIR/launch-java-main.sh"
  "$SCRIPT_DIR/launch-gradle-daemon.sh"
  "$SCRIPT_DIR/launch-spring-boot.sh"
  "$SCRIPT_DIR/launch-node-script.sh"
  "$SCRIPT_DIR/launch-npm-dev.sh"
  "$SCRIPT_DIR/launch-pnpm-repo.sh"
  "$SCRIPT_DIR/launch-memory-hog.sh"
  "$SCRIPT_DIR/launch-cpu-hog.sh"
)

if [[ "$DRY_RUN" -eq 1 ]]; then
  printf '%s\n' "Fixture matrix launch order:"
  for launcher in "${launchers[@]}"; do
    printf '  %s\n' "$launcher"
  done
  exit 0
fi

run_dir="$(monitor_fixtures_run_dir)"
pids_file="$run_dir/fixture-matrix.pids"
: > "$pids_file"

cleanup() {
  if [[ -f "$pids_file" ]]; then
    while IFS= read -r pid; do
      [[ -n "$pid" ]] || continue
      kill "$pid" >/dev/null 2>&1 || true
    done < "$pids_file"
  fi
}

trap cleanup EXIT INT TERM

for launcher in "${launchers[@]}"; do
  monitor_fixtures_log "starting $(basename "$launcher")"
  bash "$launcher" >>"$run_dir/fixture-matrix.log" 2>&1 &
  echo "$!" >>"$pids_file"
done

if [[ -n "$RUN_FOR_SECONDS" ]]; then
  (
    sleep "$RUN_FOR_SECONDS"
    kill -TERM "$$"
  ) &
fi

wait

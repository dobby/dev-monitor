#!/usr/bin/env bash

set -euo pipefail

monitor_fixtures_root() {
  cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd
}

monitor_fixtures_run_dir() {
  local root
  root="$(monitor_fixtures_root)"
  mkdir -p "$root/.run"
  printf '%s\n' "$root/.run"
}

monitor_fixtures_build_dir() {
  local root
  root="$(monitor_fixtures_root)"
  mkdir -p "$root/.build"
  printf '%s\n' "$root/.build"
}

monitor_fixtures_log() {
  printf '[%s] %s\n' "$(basename "$0")" "$*"
}

require_command() {
  local name="$1"
  if ! command -v "$name" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$name" >&2
    exit 1
  fi
}

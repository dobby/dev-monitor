#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command gradle

ROOT_DIR="$(monitor_fixtures_root)"
PROJECT_DIR="$ROOT_DIR/fixtures/gradle-daemon"

cleanup() {
  gradle -p "$PROJECT_DIR" --stop >/dev/null 2>&1 || true
}

trap cleanup EXIT
trap 'cleanup; exit 0' INT TERM

gradle -p "$PROJECT_DIR" --daemon daemonFixture >/dev/null

while true; do
  sleep 60
done

#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command gradle

ROOT_DIR="$(monitor_fixtures_root)"
PROJECT_DIR="$ROOT_DIR/fixtures/spring-boot"

exec gradle -p "$PROJECT_DIR" bootRun

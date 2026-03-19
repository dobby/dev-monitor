#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command pnpm

ROOT_DIR="$(monitor_fixtures_root)"
exec pnpm --dir "$ROOT_DIR/fixtures/pnpm-repo" dev

#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command npm

ROOT_DIR="$(monitor_fixtures_root)"
exec npm run dev --prefix "$ROOT_DIR/fixtures/npm-dev"

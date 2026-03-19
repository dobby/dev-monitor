#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command ruby

ROOT_DIR="$(monitor_fixtures_root)"
exec ruby "$ROOT_DIR/fixtures/memory-hog/memory-hog.rb"

#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command javac
require_command java

ROOT_DIR="$(monitor_fixtures_root)"
BUILD_DIR="$(monitor_fixtures_build_dir)/java-main"
SRC_DIR="$ROOT_DIR/fixtures/java-main/src"
CLASSES_DIR="$BUILD_DIR/classes"

mkdir -p "$CLASSES_DIR"

sources="$(find "$SRC_DIR" -name '*.java' | sort)"
# shellcheck disable=SC2086
javac -d "$CLASSES_DIR" $sources
exec java -cp "$CLASSES_DIR" com.devmonitor.fixtures.MainClassFixtureMain

#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

require_command javac
require_command jar
require_command java

ROOT_DIR="$(monitor_fixtures_root)"
BUILD_DIR="$(monitor_fixtures_build_dir)/java-jar"
SRC_DIR="$ROOT_DIR/fixtures/java-jar/src"
CLASSES_DIR="$BUILD_DIR/classes"
JAR_FILE="$BUILD_DIR/dev-monitor-java-jar.jar"

mkdir -p "$CLASSES_DIR"

sources="$(find "$SRC_DIR" -name '*.java' | sort)"
# shellcheck disable=SC2086
javac -d "$CLASSES_DIR" $sources
jar --create --file "$JAR_FILE" --main-class com.devmonitor.fixtures.JarFixtureMain -C "$CLASSES_DIR" .
exec java -jar "$JAR_FILE"

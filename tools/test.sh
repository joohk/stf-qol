#!/usr/bin/env bash
# Builds and runs Conflict Watch's self-tests: the save reading, the diffing, the wording and the filters, against
# fixture saves made in a temporary folder. Nothing touches the game or its saves.
#
#   tools/test.sh
#
# If Star Traders: Frontiers (Mods) is installed, the fixtures use the game's own save schema (datag.mp3) and the
# tests also check that every column Conflict Watch reads is in it. STF_MODS_RESOURCES overrides where to look.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=swift_env.sh
. "$ROOT/tools/swift_env.sh"

SDK="$(pick_sdk)"
BUILD="$ROOT/dist/build"
mkdir -p "$BUILD"
SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(core_sources "$ROOT")
swiftc -swift-version 5 -sdk "$SDK" -module-name ConflictWatchTests -o "$BUILD/selftest" \
  "${SOURCES[@]}" "$ROOT/conflict-watch/Tests/main.swift"
"$BUILD/selftest" "$@"

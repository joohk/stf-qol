#!/usr/bin/env bash
# Builds Conflict Watch into "dist/Conflict Watch.app" (Apple silicon and Intel), signed ad hoc.
#
#   tools/build.sh           build the app
#   tools/build.sh --zip     also zip it for a release: dist/ConflictWatch-<version>.zip
#   tools/build.sh --host    build for this Mac's processor only (faster)
#
# Needs only the Command Line Tools (xcode-select --install); no Xcode project or Swift package.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=swift_env.sh
. "$ROOT/tools/swift_env.sh"

ZIP=0
ARCHS=(arm64 x86_64)
for arg in "$@"; do
  case "$arg" in
    --zip) ZIP=1 ;;
    --host) ARCHS=("$(uname -m)") ;;
    *) echo "unknown option $arg" >&2; exit 2 ;;
  esac
done

SDK="$(pick_sdk)"
VERSION="$(tr -d '[:space:]' < "$ROOT/conflict-watch/VERSION")"
BUILD="$ROOT/dist/build"
APP="$ROOT/dist/Conflict Watch.app"
mkdir -p "$BUILD"

SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(core_sources "$ROOT"; app_sources "$ROOT")

echo "Conflict Watch $VERSION, SDK $(basename "$SDK"), ${ARCHS[*]}"
BINS=()
for arch in "${ARCHS[@]}"; do
  swiftc -O -swift-version 5 -sdk "$SDK" -target "$arch-apple-macos13.0" -module-name ConflictWatch \
    -o "$BUILD/ConflictWatch-$arch" "${SOURCES[@]}"
  BINS+=("$BUILD/ConflictWatch-$arch")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/ConflictWatch"
sed "s/__VERSION__/$VERSION/g" "$ROOT/conflict-watch/Info.plist" > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign - --timestamp=none "$APP" >/dev/null
echo "Built $APP"

if [ "$ZIP" = 1 ]; then
  OUT="$ROOT/dist/ConflictWatch-$VERSION.zip"
  rm -f "$OUT"
  (cd "$ROOT/dist" && ditto -c -k --keepParent "Conflict Watch.app" "$OUT")
  echo "Zipped $OUT"
fi

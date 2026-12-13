# Sourced by build.sh and test.sh. Picks a macOS SDK the installed Swift compiler can use.
#
# Some Command Line Tools installs ship a newer SDK than their compiler understands ("this SDK is not supported by
# the compiler"). This tries the default SDK first, then every other installed one, newest first, and keeps the
# first that compiles a one-line AppKit program. Set SDKROOT to skip the search.

pick_sdk() {
  if [ -n "${SDKROOT:-}" ]; then
    echo "$SDKROOT"
    return 0
  fi
  local probe d
  probe="$(mktemp -d)"
  printf 'import AppKit\nimport SQLite3\nprint(NSApplication.self)\n' > "$probe/probe.swift"
  local candidates=()
  d="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
  [ -n "$d" ] && candidates+=("$d")
  while IFS= read -r d; do
    candidates+=("$d")
  done < <(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX[0-9]*.sdk \
                 /Applications/Xcode*.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX[0-9]*.sdk \
                 2>/dev/null | sort -rV)
  for d in "${candidates[@]}"; do
    if swiftc -sdk "$d" -typecheck "$probe/probe.swift" >/dev/null 2>&1; then
      rm -rf "$probe"
      echo "$d"
      return 0
    fi
  done
  rm -rf "$probe"
  echo "No installed macOS SDK works with $(swiftc --version 2>&1 | head -1)." >&2
  echo "Install or update Xcode or the Command Line Tools (xcode-select --install)." >&2
  return 1
}

# Every source of the app, in a stable order.
core_sources() {
  find "$1/conflict-watch/Sources/Core" -name '*.swift' | sort
}

app_sources() {
  find "$1/conflict-watch/Sources/App" -name '*.swift' | sort
}

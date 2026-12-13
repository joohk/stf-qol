#!/usr/bin/env bash
# This repo is public. This check stops commits and pushes that would publish personal details.
#
#   tools/check_public.sh staged    check the staged files and the identity about to commit (pre-commit hook)
#   tools/check_public.sh push      check the commits about to be pushed (pre-push hook; reads git's stdin)
#   tools/check_public.sh all       check every tracked file and every commit
#
# Always blocked:
#   - home-folder paths with a user name in them (/Users/<name>/..., /home/<name>/..., C:\Users\<name>\...)
#   - commits whose author or committer email isn't a GitHub noreply address
# Also blocked: anything matching a line of .git/info/private-patterns (case-insensitive extended regular
# expressions, one per line, # for comments). That file lives inside .git, so it is never committed: put your real
# name, personal email and local user names there.
#
# tools/install_hooks.sh wires this into the repo's hooks.
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
MODE="${1:-staged}"

PATTERNS='/Users/[A-Za-z0-9._-]+/|/home/[A-Za-z0-9._-]+/|[A-Za-z]:\\+Users\\+[A-Za-z0-9._-]+'
PRIVATE_FILE="$(git rev-parse --git-path info/private-patterns)"
if [ -f "$PRIVATE_FILE" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    PATTERNS="$PATTERNS|$line"
  done < "$PRIVATE_FILE"
else
  echo "check_public: note: no $PRIVATE_FILE, so only the generic checks run" >&2
fi
NOREPLY='@users\.noreply\.github\.com$'
# This script names the patterns themselves, so it is the one file not scanned.
EXCLUDE=(':!tools/check_public.sh')
FAIL=0

scan_tree() {   # scan_tree <--cached | tree-ish>
  local out
  if out="$(git grep -I -n -i -E -e "$PATTERNS" "$1" -- . "${EXCLUDE[@]}" 2>/dev/null)"; then
    echo "check_public: personal details in files ($1):" >&2
    echo "$out" | sed 's/^/  /' | cut -c1-200 >&2
    FAIL=1
  fi
}

check_ident() {   # check_ident <label> <name> <email>
  if ! [[ "$3" =~ $NOREPLY ]]; then
    echo "check_public: $1 email '$3' isn't a GitHub noreply address (git config user.email)" >&2
    FAIL=1
  fi
  if printf '%s\n' "$2" | grep -q -i -E -e "$PATTERNS"; then
    echo "check_public: $1 name '$2' matches a private pattern (git config user.name)" >&2
    FAIL=1
  fi
}

check_commit() {   # check_commit <sha>
  local an ae cn ce msg
  an="$(git log -1 --format=%an "$1")"; ae="$(git log -1 --format=%ae "$1")"
  cn="$(git log -1 --format=%cn "$1")"; ce="$(git log -1 --format=%ce "$1")"
  check_ident "commit $(git rev-parse --short "$1") author" "$an" "$ae"
  check_ident "commit $(git rev-parse --short "$1") committer" "$cn" "$ce"
  msg="$(git log -1 --format=%B "$1")"
  if printf '%s\n' "$msg" | grep -q -i -E -e "$PATTERNS"; then
    echo "check_public: commit $(git rev-parse --short "$1")'s message matches a private pattern" >&2
    FAIL=1
  fi
}

case "$MODE" in
  staged)
    scan_tree --cached
    ident() { git var "$1" | sed -E 's/ [0-9]+ [+-][0-9]{4}$//'; }
    for who in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
      id="$(ident "$who")"
      check_ident "${who%_IDENT}" "${id% <*}" "$(echo "$id" | sed -E 's/.*<(.*)>.*/\1/')"
    done
    ;;
  push)
    ZERO='0000000000000000000000000000000000000000'
    while read -r _local_ref local_sha _remote_ref remote_sha; do
      [ "$local_sha" = "$ZERO" ] && continue   # deleting a branch
      if [ "$remote_sha" = "$ZERO" ]; then
        range=("$local_sha" --not --remotes)
      else
        range=("$remote_sha..$local_sha")
      fi
      while IFS= read -r c; do
        check_commit "$c"
      done < <(git rev-list "${range[@]}")
      scan_tree "$local_sha"
    done
    ;;
  all)
    scan_tree HEAD
    while IFS= read -r c; do check_commit "$c"; done < <(git rev-list HEAD)
    ;;
  *)
    echo "usage: tools/check_public.sh staged|push|all" >&2
    exit 2
    ;;
esac

if [ "$FAIL" = 1 ]; then
  echo "check_public: blocked. Fix the above (or, if it is a false alarm, adjust .git/info/private-patterns)." >&2
  exit 1
fi

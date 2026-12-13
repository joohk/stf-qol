#!/usr/bin/env bash
# Publishes docs/wiki/ to the repo's GitHub wiki (the Wiki tab), which is a separate git repo: <repo>.wiki.git.
#
#   tools/publish_wiki.sh            publish docs/wiki as one new commit on the wiki
#   tools/publish_wiki.sh --scrub    replace the wiki's whole history with one commit of docs/wiki (see below)
#   tools/publish_wiki.sh --check    list who authored the wiki's commits; fail if any isn't a noreply address
#   --repo OWNER/NAME                another repo than this checkout's origin
#
# GitHub only creates the wiki repo when its first page is saved in the web UI (Wiki tab > Create the first page >
# Save), and that commit carries the name and email on your GitHub account, which may be your real ones. --scrub
# fixes that: it force-pushes a fresh history whose single commit is authored as this checkout's identity, so the
# web-made commit is no longer in the wiki's history. Run it right after creating the first page. (GitHub may keep
# the old commit reachable by its hash for a while; its History page no longer lists it.)
#
# Pages keep their names. Links between pages are written "Page.md" so they work when browsing the repo; the wiki
# wants "Page", so the ".md" is dropped on the way.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE=publish
REPO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --scrub) MODE=scrub; shift ;;
    --check) MODE=check; shift ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
if [ -z "$REPO" ]; then
  REPO="$(git -C "$ROOT" remote get-url origin | sed -E 's#(git@github\.com:|https://github\.com/)##; s#\.git$##')"
fi
[[ "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || { echo "can't tell the repo; pass --repo OWNER/NAME" >&2; exit 2; }

# The wiki's commits are public: commit only as this checkout's own identity, and only with a noreply address.
NAME="$(git -C "$ROOT" config user.name || true)"
EMAIL="$(git -C "$ROOT" config user.email || true)"
case "$EMAIL" in
  *@users.noreply.github.com) ;;
  *) echo "refusing: set a GitHub noreply user.email in this checkout (git config user.email ...)" >&2; exit 1 ;;
esac
PRIVATE_FILE="$(git -C "$ROOT" rev-parse --git-path info/private-patterns)"
case "$PRIVATE_FILE" in /*) ;; *) PRIVATE_FILE="$ROOT/$PRIVATE_FILE" ;; esac
PATTERNS='/Users/[A-Za-z0-9._-]+/|/home/[A-Za-z0-9._-]+/'
if [ -f "$PRIVATE_FILE" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    PATTERNS="$PATTERNS|$line"
  done < "$PRIVATE_FILE"
fi
if printf '%s\n' "$NAME" | grep -q -i -E -e "$PATTERNS"; then
  echo "refusing: user.name '$NAME' matches a private pattern" >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
WIKI_URL="${WIKI_URL:-https://github.com/$REPO.wiki.git}"   # override only for testing
if ! git clone --quiet "$WIKI_URL" "$WORK/wiki" 2>/dev/null; then
  echo "No wiki repo yet. Open https://github.com/$REPO/wiki, click 'Create the first page', save it," >&2
  echo "then run: tools/publish_wiki.sh --scrub" >&2
  exit 1
fi
cd "$WORK/wiki"
BRANCH="$(git symbolic-ref --short HEAD)"

list_authors() {
  local bad=0 noreply='@users\.noreply\.github\.com>$'
  while IFS=$'\t' read -r sha an ae cn ce subject; do
    flag=""
    for who in "$an <$ae>" "$cn <$ce>"; do
      if ! [[ "$who" =~ $noreply ]] || printf '%s\n' "$who" | grep -q -i -E -e "$PATTERNS"; then
        flag="  <- not anonymous"
        bad=1
      fi
    done
    printf '  %s  %s  %s%s\n' "$sha" "$an" "$subject" "$flag"
  done < <(git log --format=$'%h\t%an\t%ae\t%cn\t%ce\t%s' "$BRANCH")
  return "$bad"
}

if [ "$MODE" = check ]; then
  echo "Wiki commits on $REPO ($BRANCH):"
  if list_authors; then echo "All anonymous."; else echo "Run tools/publish_wiki.sh --scrub to replace the history." >&2; exit 1; fi
  exit 0
fi

if [ "$MODE" = scrub ]; then
  git checkout --quiet --orphan scrubbed
  git rm -r --quiet --cached . >/dev/null 2>&1 || true
  find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
fi

rsync -a --delete --exclude .git "$ROOT/docs/wiki/" "$WORK/wiki/"
# (Page.md) and (Page.md#anchor) -> (Page) and (Page#anchor); images/ stays as it is.
find . -name '*.md' -not -path './.git/*' -exec perl -pi -e 's/\]\((?!https?:|images\/)([A-Za-z0-9_-]+)\.md(#[^)]*)?\)/]($1$2)/g' {} +
find . -name '*.md' -not -path './.git/*' -exec perl -pi -e 's/href="(?!https?:|images\/)([A-Za-z0-9_-]+)\.md(#[^"]*)?"/href="$1$2"/g' {} +
if grep -r -l -i -E -e "$PATTERNS" --exclude-dir=.git . >/dev/null 2>&1; then
  echo "refusing: the wiki pages match a private pattern:" >&2
  grep -r -n -i -E -e "$PATTERNS" --exclude-dir=.git . | cut -c1-160 >&2
  exit 1
fi
git config user.name "$NAME"
git config user.email "$EMAIL"
git add -A
SRC="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo "not yet committed")"
if [ "$MODE" = scrub ]; then
  git commit --quiet -m "Wiki from docs/wiki ($SRC)"
  git push --quiet --force origin "scrubbed:$BRANCH"
  git fetch --quiet origin
  git checkout --quiet -B "$BRANCH" "origin/$BRANCH"
  echo "Replaced the wiki's history with one commit as $NAME."
  list_authors || { echo "Something is still not anonymous: check the list above." >&2; exit 1; }
else
  git commit --quiet -m "Wiki from docs/wiki ($SRC)" || { echo "The wiki is already up to date."; exit 0; }
  git push --quiet origin "$BRANCH"
fi
echo "Published to https://github.com/$REPO/wiki"

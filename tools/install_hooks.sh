#!/usr/bin/env bash
# Installs this repo's git hooks: tools/check_public.sh runs before every commit and every push.
# Run once per clone. Then put your private patterns (real name, personal email, local user names) in
# .git/info/private-patterns, one per line; that file is never committed.
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
HOOKS="$(git rev-parse --git-path hooks)"
mkdir -p "$HOOKS"
for pair in "pre-commit:staged" "pre-push:push"; do
  hook="${pair%%:*}"; mode="${pair#*:}"
  cat > "$HOOKS/$hook" <<EOF
#!/usr/bin/env bash
exec "\$(git rev-parse --show-toplevel)/tools/check_public.sh" $mode
EOF
  chmod +x "$HOOKS/$hook"
  echo "installed $hook"
done
PRIVATE="$(git rev-parse --git-path info/private-patterns)"
if [ ! -f "$PRIVATE" ]; then
  mkdir -p "$(dirname "$PRIVATE")"
  printf '# One case-insensitive extended regular expression per line. Never committed.\n' > "$PRIVATE"
  echo "created $PRIVATE: add your real name, personal email and local user names to it"
fi
echo "Commits must use a GitHub noreply email: git -C \"$ROOT\" config user.email <id>+<user>@users.noreply.github.com"

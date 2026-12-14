#!/bin/sh
# Claude Code Stop hook: a turn can't end while scripts/check.sh fails. It runs only when files the check
# covers have uncommitted changes (committed work is checked by .githooks/pre-commit and CI), and lets the
# turn end after one retry, telling the user what still fails, so it can't loop.
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" || exit 0
input=$(cat)
changed=$(git status --porcelain -- Amainar AmainarTests project.yml CLAUDE.md AGENTS.md README.md \
  .swiftlint.yml scripts/check.sh 2>/dev/null)
[ -n "$changed" ] || exit 0
output=$(scripts/check.sh 2>&1) && exit 0
if [ "$(printf '%s' "$input" | jq -r '.stop_hook_active')" = true ]; then
  jq -n --arg message "scripts/check.sh still fails:
$output" '{systemMessage: $message}'
  exit 0
fi
printf '%s\n\nscripts/check.sh fails. Fix what this turn changed before ending it. If a failure comes from changes you did not make, leave them alone and tell the user.\n' "$output" >&2
exit 2

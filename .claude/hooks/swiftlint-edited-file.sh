#!/bin/zsh
# Claude Code PostToolUse hook (Edit|Write|MultiEdit): lints the Swift file just edited, and only that file.
# On a violation it exits 2, which hands SwiftLint's output back to Claude. The analyzer runs in CI only.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
root=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
file=$(jq -r '.tool_input.file_path // empty')
case $file in
  "$root"/Amainar/*.swift|"$root"/AmainarTests/*.swift) ;;
  *) exit 0 ;;
esac
[[ -f $file ]] || exit 0
if ! command -v swiftlint >/dev/null; then
  echo "SwiftLint isn't installed: brew install swiftlint" >&2
  exit 2
fi
cd "$root" && output=$(swiftlint lint --strict --quiet "$file" 2>&1) && exit 0
print -r -- "$output" >&2
exit 2

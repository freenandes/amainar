#!/bin/zsh
# Claude Code PreToolUse hook (Bash): `gh pr create` waits until SwiftLint's analyzer has passed on the code as it
# is now, when the branch changes Swift code. CI runs the analyzer only weekly (macOS minutes cost 10× on a
# private repo), so each pull request gets it here. Exit 2 blocks the command and tells Claude what to do.
setopt extendedglob
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command=$(jq -r '.tool_input.command // empty')

# Only a command that runs it, not one that merely mentions it: split at ; & | ( ) and newlines.
runs_pr_create=false
for segment in ${(f)${command//[;&|()]/$'\n'}}; do
  [[ ${segment##[[:space:]]#} == gh[[:space:]]##pr[[:space:]]##create(|[[:space:]]*) ]] && runs_pr_create=true
done
$runs_pr_create || exit 0

cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" || exit 0
base=$(git merge-base origin/main HEAD 2>/dev/null) || exit 0
git diff --quiet "$base" -- '*.swift' .swiftlint.yml && exit 0 # no Swift changes: nothing to analyze
scripts/analyzed.sh && exit 0
cat >&2 <<'MSG'
SwiftLint's analyzer hasn't passed on this code, and CI only runs it weekly. Run `scripts/build.sh --analyze`
(a clean build: a few minutes, so in the background), fix what it reports, then open the pull request and say
in its description that the analyzer passed. If it can't run, tell the user why instead of opening the PR.
MSG
exit 2

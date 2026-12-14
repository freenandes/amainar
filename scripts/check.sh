#!/bin/sh
# The check people, CI and Claude Code run before calling something done: budgets that keep Amainar small,
# then SwiftLint. A few seconds, no build. Budgets only go down: lower one when code is deleted, and raise
# one only with the maintainer's OK.

MAX_SWIFT_LINES=4000                 # Amainar/**/*.swift without blank or comment lines; tests don't count
ALLOWED_PACKAGES="KeyboardShortcuts" # every package in project.yml must be listed here
MAX_AGENT_DOC_LINES=150              # CLAUDE.md + AGENTS.md, loaded into every agent session (target: 60)
MAX_README_LINES=150
MAX_SWIFTLINT_DISABLES=2             # swiftlint:disable comments in Amainar/ and AmainarTests/

cd "$(dirname "$0")/.." || exit 1
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
failed=0

fail() {
  echo "$1" >&2
  failed=1
}

swift_lines=$(find Amainar -name '*.swift' -exec awk '
  FNR == 1 { inblock = 0 }
  { sub(/^[ \t]+/, "") }
  inblock { if (index($0, "*/")) inblock = 0; next }
  /^\/\*/ { if (!index($0, "*/")) inblock = 1; next }
  $0 == "" || /^\/\// { next }
  { n++ }
  END { print n + 0 }' {} +)
[ "$swift_lines" -le "$MAX_SWIFT_LINES" ] ||
  fail "Budget: $swift_lines lines of Swift in Amainar/ > $MAX_SWIFT_LINES. Simplify or delete code to make room before adding more."

packages=$(awk '/^packages:/ { p = 1; next } /^[^ #]/ { p = 0 }
  p && /^  [^ #]/ { sub(/^  /, ""); sub(/:.*/, ""); print }' project.yml)
for package in $packages; do
  case " $ALLOWED_PACKAGES " in
    *" $package "*) ;;
    *) fail "Budget: package $package in project.yml isn't allowed (allowed: $ALLOWED_PACKAGES). Use Apple's APIs instead; a new package needs the maintainer's OK." ;;
  esac
done

agent_doc_lines=$(awk 'END { print NR }' CLAUDE.md AGENTS.md)
[ "$agent_doc_lines" -le "$MAX_AGENT_DOC_LINES" ] ||
  fail "Budget: CLAUDE.md + AGENTS.md have $agent_doc_lines lines > $MAX_AGENT_DOC_LINES. Every agent session loads them: cut or merge rules before adding one."

readme_lines=$(awk 'END { print NR }' README.md)
[ "$readme_lines" -le "$MAX_README_LINES" ] ||
  fail "Budget: README.md has $readme_lines lines > $MAX_README_LINES. Cut or merge before adding."

disables=$(grep -ro --include='*.swift' 'swiftlint:disable' Amainar AmainarTests | wc -l | tr -d ' ')
[ "$disables" -le "$MAX_SWIFTLINT_DISABLES" ] ||
  fail "Budget: $disables swiftlint:disable comments > $MAX_SWIFTLINT_DISABLES. Fix the code instead of silencing the rule; a new false positive needs the maintainer's OK."

if ! command -v swiftlint >/dev/null 2>&1; then
  fail "Lint: SwiftLint isn't installed: brew install swiftlint"
elif ! swiftlint lint --strict --quiet; then
  fail "Lint: fix the violations above in the code, not in .swiftlint.yml."
fi

[ "$failed" -eq 0 ] || exit 1
echo "check: ok (Swift $swift_lines/$MAX_SWIFT_LINES lines, agent docs $agent_doc_lines/$MAX_AGENT_DOC_LINES," \
  "README $readme_lines/$MAX_README_LINES, disables $disables/$MAX_SWIFTLINT_DISABLES, packages: $packages)"

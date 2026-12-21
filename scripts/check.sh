#!/bin/sh
# The check people, CI and Claude Code run before calling something done: budgets that keep Amainar small,
# privacy checks, then SwiftLint. A few seconds, no build. Budgets only go down: lower one when code is
# deleted, and raise one only with the maintainer's OK.

MAX_SWIFT_LINES=4500          # Amainar/**/*.swift without blank or comment lines; tests don't count
ALLOWED_PACKAGES=""                  # every package in project.yml must be listed here: none
MAX_AGENT_DOC_LINES=59               # CLAUDE.md + AGENTS.md, loaded into every agent session
MAX_README_LINES=150
MAX_SWIFTLINT_DISABLES=2             # swiftlint:disable comments in Amainar/ and AmainarTests/

# Privacy: "Amainar makes no network connections" (README), and the hardened runtime keeps other code out of
# Amainar and its permissions. A grep catches the plain cases, which is enough for reviewed code. Changing
# either list needs the maintainer's OK, together with the README.
NETWORK_APIS='URLSession|NSURLConnection|import Network|NWConnection|import WebKit|CFSocket|CFStream'
RUNTIME_EXCEPTIONS='com\.apple\.security\.(get-task-allow|cs\.[a-z-]+)'  # every runtime exception is cs.*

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

networking=$(grep -rlE --include='*.swift' "$NETWORK_APIS" Amainar | tr '\n' ' ')
[ -z "$networking" ] ||
  fail "Privacy: networking ($NETWORK_APIS) in ${networking% }. Amainar makes no network connections: network access needs the maintainer's OK."

exceptions=$(grep -ohE "$RUNTIME_EXCEPTIONS" project.yml Amainar/Resources/Amainar.entitlements | sort -u | tr '\n' ' ')
[ -z "$exceptions" ] ||
  fail "Privacy: the entitlements weaken the hardened runtime (${exceptions% }), so other code could act with Amainar's permissions. That needs the maintainer's OK."

# Exactly one setting, project-wide: a target or configuration can't turn it off. build.sh keeps get-task-allow,
# which Xcode adds to Debug builds, out of the signed app.
[ "$(grep -E '^ *ENABLE_HARDENED_RUNTIME:' project.yml)" = "    ENABLE_HARDENED_RUNTIME: YES" ] &&
  grep -q 'CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO' scripts/build.sh ||
  fail "Privacy: project.yml must set ENABLE_HARDENED_RUNTIME: YES once, for every build, and scripts/build.sh must keep CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO. Weakening either needs the maintainer's OK."

if ! command -v swiftlint >/dev/null 2>&1; then
  fail "Lint: SwiftLint isn't installed: brew install swiftlint"
elif ! swiftlint lint --strict --quiet; then
  fail "Lint: fix the violations above in the code, not in .swiftlint.yml."
fi

[ "$failed" -eq 0 ] || exit 1
echo "check: ok (Swift $swift_lines/$MAX_SWIFT_LINES lines, agent docs $agent_doc_lines/$MAX_AGENT_DOC_LINES," \
  "README $readme_lines/$MAX_README_LINES, disables $disables/$MAX_SWIFTLINT_DISABLES, packages: $packages)"

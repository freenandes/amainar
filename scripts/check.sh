#!/bin/sh
# The check people, CI and Claude Code run before calling something done: budgets that keep Amainar small,
# privacy checks, references in the docs, then SwiftLint. A few seconds, no build. Raise a budget only with the
# maintainer's OK. Lower the Swift one when code is deleted; the comment and doc caps are generous on purpose,
# and AGENTS.md says how to stay well under them.

MAX_SWIFT_LINES=4600         # Amainar/**/*.swift without blank or comment lines; tests don't count
MAX_COMMENT_LINES=800                # // and /// lines in Amainar/
ALLOWED_PACKAGES=""                  # every package in project.yml must be listed here: none
MAX_AGENT_DOC_LINES=100              # CLAUDE.md + AGENTS.md, loaded into every agent session
MAX_AGENT_DOC_WORDS=1000
MAX_README_LINES=150
MAX_README_WORDS=1500
MAX_SWIFTLINT_DISABLES=2             # swiftlint:disable comments in Amainar/ and AmainarTests/
SHARED_DOC_TERMS="main open Core/"   # terms in backticks that README.md and AGENTS.md may both use, besides scripts/

# Privacy: Amainar makes no network connections but the update check the user turns on (README), and the hardened
# runtime keeps other code out of Amainar and its permissions. A grep catches the plain cases, which is enough for
# reviewed code. Changing any of these needs the maintainer's OK, together with the README.
NETWORK_APIS='URLSession|NSURLConnection|import Network|NWConnection|import WebKit|CFSocket|CFStream'
NETWORK_FILE=Amainar/App/UpdateCheck.swift  # the only file that may use them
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

over_cap="If nothing can go and the addition matters, stop and ask the maintainer to raise the cap: never leave it out quietly."

comment_lines=$(find Amainar -name '*.swift' -exec cat {} + | awk '{ sub(/^[ \t]+/, "") } /^\/\// { n++ } END { print n + 0 }')
[ "$comment_lines" -le "$MAX_COMMENT_LINES" ] ||
  fail "Budget: $comment_lines comment lines in Amainar/ > $MAX_COMMENT_LINES. A comment says why the code is the way it is: delete the ones that say what it does. $over_cap"

agent_doc_lines=$(awk 'END { print NR }' CLAUDE.md AGENTS.md)
agent_doc_words=$(cat CLAUDE.md AGENTS.md | wc -w | tr -d ' ')
[ "$agent_doc_lines" -le "$MAX_AGENT_DOC_LINES" ] && [ "$agent_doc_words" -le "$MAX_AGENT_DOC_WORDS" ] ||
  fail "Budget: CLAUDE.md + AGENTS.md have $agent_doc_lines lines and $agent_doc_words words (max $MAX_AGENT_DOC_LINES and $MAX_AGENT_DOC_WORDS). Every agent session loads them: cut or merge rules before adding one. $over_cap"

readme_lines=$(awk 'END { print NR }' README.md)
readme_words=$(wc -w < README.md | tr -d ' ')
[ "$readme_lines" -le "$MAX_README_LINES" ] && [ "$readme_words" -le "$MAX_README_WORDS" ] ||
  fail "Budget: README.md has $readme_lines lines and $readme_words words (max $MAX_README_LINES and $MAX_README_WORDS). Cut or merge before adding. $over_cap"

# What the docs point to must exist: relative links and their #anchors, repo paths in backticks (in .swiftlint.yml
# too) and the Swift names AGENTS.md mentions. A term in backticks lives in README.md or AGENTS.md, not both.
refs=$(awk -v shared=" $SHARED_DOC_TERMS " '
  FNR == 1 { fence = 0 }
  /^```/ { fence = !fence; next }
  fence { next }
  FILENAME ~ /\.md$/ {
    s = $0
    while (match(s, /[]][(][^)]+[)]/)) {
      t = substr(s, RSTART + 2, RLENGTH - 3); s = substr(s, RSTART + RLENGTH)
      if (t !~ /^[a-z]+:/) print "link", FILENAME, t
    }
  }
  {
    s = $0
    while (match(s, /`[^`]+`/)) {
      t = substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH)
      seen[FILENAME, t] = 1; terms[t] = 1
      p = t; sub(/ .*/, "", p)
      if (p !~ /^[~\/-]/ && p !~ /[<>*$]/ && (p ~ /\// || p ~ /\.(md|swift|yml|sh|xcconfig|json|xcstrings)$/))
        print "path", FILENAME, p
      else if (FILENAME == "AGENTS.md" && t ~ /^@?[A-Za-z_][A-Za-z0-9_.]*([(][A-Za-z_:]*[)])?$/ && t ~ /[A-Z(]/)
        print "name", FILENAME, t
    }
  }
  END {
    for (t in terms)
      if (seen["README.md", t] && seen["AGENTS.md", t] && !index(shared, " " t " ") && t !~ /^scripts\//)
        print "shared", "README.md", t
  }' README.md AGENTS.md .swiftlint.yml)

anchors() {  # the #anchors GitHub gives a Markdown file's headings
  awk '/^```/ { f = !f } !f && /^#+ / { s = tolower($0); sub(/^#+ +/, "", s)
    gsub(/[^a-z0-9 _-]/, "", s); gsub(/ /, "-", s); print s }' "$1"
}

in_repo() {  # a path, a file or folder name in the sources, or something git ignores
  [ -e "${1%/}" ] && return 0
  case $1 in
    */?*) ;;
    *) [ -n "$(find Amainar AmainarTests scripts -name "${1%/}" | head -n 1)" ] && return 0 ;;
  esac
  while IFS= read -r pattern; do
    pattern=${pattern#/}; pattern=${pattern%/}
    [ -n "$pattern" ] || continue
    case ${1%/} in $pattern | $pattern/*) return 0 ;; esac
  done < .gitignore
  return 1
}

while read -r kind file ref; do
  case $kind in
    link)
      path=${ref%%#*}; anchor=${ref#"$path"}; anchor=${anchor#\#}
      [ -n "$path" ] || path=$file
      if [ ! -e "$path" ]; then
        fail "Docs: $file links to $ref, which doesn't exist. Fix or cut the link."
      elif [ -n "$anchor" ] && ! anchors "$path" | grep -qxF -- "$anchor"; then
        fail "Docs: $file links to $ref, but $path has no heading for #$anchor. Fix or cut the link."
      fi ;;
    path) in_repo "$ref" || fail "Docs: $file mentions \`$ref\`, which isn't in the repo. Fix or cut the mention." ;;
    name)
      key=${ref#@}; key=${key%%"("*}; key=${key##*.}
      grep -rqwF -- "$key" Amainar AmainarTests ||
        fail "Docs: $file mentions \`$ref\`, which isn't in Amainar/ or AmainarTests/. Fix or cut the mention." ;;
    shared) fail "Docs: \`$ref\` is in both README.md and AGENTS.md. One home per fact: README.md explains, AGENTS.md holds the rules." ;;
  esac
done <<EOF
$refs
EOF

# A section of AGENTS.md named anywhere in the repo, in quotes after its file name, must be one of its headings.
sections=$(grep -rhoE 'AGENTS\.md, "[^"]+"' README.md AGENTS.md CLAUDE.md .swiftlint.yml .github .githooks scripts \
  Amainar AmainarTests | sort -u)
while IFS= read -r mention; do
  [ -n "$mention" ] || continue
  section=${mention#*\"}; section=${section%\"}
  awk '/^#+ / { sub(/^#+ +/, ""); print }' AGENTS.md | grep -qxF -- "$section" ||
    fail "Docs: $mention names a section AGENTS.md doesn't have. Fix the mention."
done <<EOF
$sections
EOF

disables=$(grep -ro --include='*.swift' 'swiftlint:disable' Amainar AmainarTests | wc -l | tr -d ' ')
[ "$disables" -le "$MAX_SWIFTLINT_DISABLES" ] ||
  fail "Budget: $disables swiftlint:disable comments > $MAX_SWIFTLINT_DISABLES. Fix the code instead of silencing the rule; a new false positive needs the maintainer's OK."

networking=$(grep -rlE --include='*.swift' "$NETWORK_APIS" Amainar | grep -vxF "$NETWORK_FILE" | tr '\n' ' ')
[ -z "$networking" ] ||
  fail "Privacy: networking ($NETWORK_APIS) in ${networking% }. Only $NETWORK_FILE may connect: any other network access needs the maintainer's OK."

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
echo "check: ok (Swift $swift_lines/$MAX_SWIFT_LINES lines, comments $comment_lines/$MAX_COMMENT_LINES lines," \
  "agent docs $agent_doc_lines/$MAX_AGENT_DOC_LINES lines $agent_doc_words/$MAX_AGENT_DOC_WORDS words," \
  "README $readme_lines/$MAX_README_LINES lines $readme_words/$MAX_README_WORDS words," \
  "disables $disables/$MAX_SWIFTLINT_DISABLES, packages: $packages)"

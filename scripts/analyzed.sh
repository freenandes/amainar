#!/bin/zsh
# Whether `scripts/build.sh --analyze` passed on the Swift code as it is now (sources and .swiftlint.yml).
# Usage: scripts/analyzed.sh           -> exit 0 if it did; 1 if the code changed since, or it never ran
#        scripts/analyzed.sh --record  -> remember the code as analyzed (build.sh --analyze does this when it passes)
set -euo pipefail
cd "$(dirname "$0")/.."
stamp=build/analyze.stamp

fingerprint() {
  { find Amainar AmainarTests -name '*.swift' -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum; shasum .swiftlint.yml; } |
    shasum | cut -d' ' -f1
}

if [[ ${1:-} == --record ]]; then
  mkdir -p build
  fingerprint > $stamp
  exit 0
fi
[[ -f $stamp && "$(< $stamp)" == "$(fingerprint)" ]]

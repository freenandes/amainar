#!/bin/zsh
# Regenerates the Xcode project and builds Amainar (Debug) into ./build/Build/Products/Debug/Amainar.app.
# Usage: scripts/build.sh            -> signed with DEVELOPMENT_TEAM from Local.xcconfig (git-ignored)
#        scripts/build.sh --adhoc    -> ad-hoc signed (compile checks only; macOS will forget permissions)
#        scripts/build.sh --test     -> run unit tests (ad-hoc)
#        scripts/build.sh --analyze  -> clean ad-hoc build that fails on compiler warnings, then SwiftLint's
#                                       analyzer rules on its compiler log.
#                                       Run before each pull request; scripts/analyzed.sh then says it passed.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet

common=(-project Amainar.xcodeproj -scheme Amainar -configuration Debug -destination "platform=macOS")
# Ad-hoc builds go to their own folder so they never replace the signed app in ./build,
# which macOS has granted permissions to (and may have as a login item).
adhoc=(-derivedDataPath build/adhoc CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
# The signed app holds real permissions, so it leaves out get-task-allow: no other process can attach to it
# as a debugger and act with those permissions.
signed=(-derivedDataPath build -allowProvisioningUpdates CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)

# Xcode registers every app it builds with Launch Services, and macOS may then open an ad-hoc copy (no
# permissions, old code) whenever it launches Amainar by bundle ID: Quit & Reopen, Spotlight, login items.
# Only the signed app stays registered.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
forget_adhoc() { "$lsregister" -u "$PWD/build/adhoc/Build/Products/Debug/Amainar.app" 2>/dev/null || true; }

# Xcode fills in the String Catalog as it builds; xcodebuild doesn't, so add Copy.swift's new strings here.
sync_strings() {
  xcrun xcstringstool sync Amainar/Resources/Localizable.xcstrings \
    --stringsdata "$1"/Build/Intermediates.noindex/Amainar.build/Debug/Amainar.build/Objects-normal/*/*.stringsdata
}

case "${1:-}" in
  --adhoc) trap forget_adhoc EXIT; xcodebuild "${common[@]}" "${adhoc[@]}" build; sync_strings build/adhoc ;;
  --test)  trap forget_adhoc EXIT; xcodebuild "${common[@]}" "${adhoc[@]}" test; sync_strings build/adhoc ;;
  --analyze)
    # The analyzer needs every file in the log: a clean build, tests included.
    trap forget_adhoc EXIT
    mkdir -p build
    xcodebuild "${common[@]}" "${adhoc[@]}" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES clean build-for-testing \
      | tee build/analyze.log
    swiftlint analyze --strict --compiler-log-path build/analyze.log
    scripts/analyzed.sh --record ;;
  *)
    [[ -f Local.xcconfig ]] || { echo "Put your Apple team ID in Local.xcconfig: see README › Building." >&2; exit 1; }
    xcodebuild "${common[@]}" "${signed[@]}" build
    sync_strings build ;;
esac

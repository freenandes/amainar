#!/bin/zsh
# Regenerates the Xcode project and builds Amainar (Debug) into ./build/Build/Products/Debug/Amainar.app.
# Usage: scripts/build.sh            -> signed with DEVELOPMENT_TEAM from Local.xcconfig (git-ignored)
#        scripts/build.sh --adhoc    -> ad-hoc signed (compile checks only; macOS will forget permissions)
#        scripts/build.sh --test     -> run unit tests (ad-hoc)
#        scripts/build.sh --analyze  -> clean ad-hoc build that fails on compiler warnings, then SwiftLint's
#                                       analyzer rules on its compiler log.
#                                       Run before each pull request; scripts/analyzed.sh then says it passed.
#        scripts/build.sh --release  -> the download for a GitHub release: a universal Release build, signed
#                                       like the first one so people keep their permissions when they update,
#                                       zipped into build/Amainar-<version>.zip. Not notarized: README › Installing.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet

config=Debug destination=platform=macOS
# This Mac's architecture alone builds faster; the download runs on every Mac, Intel included.
[[ "${1:-}" == --release ]] && config=Release destination=generic/platform=macOS
common=(-project Amainar.xcodeproj -scheme Amainar -configuration $config -destination $destination)
# Ad-hoc builds go to their own folder so they never replace the signed app in ./build,
# which macOS has granted permissions to (and may have as a login item).
adhoc=(-derivedDataPath build/adhoc CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
# The signed app holds real permissions, so it leaves out get-task-allow: no other process can attach to it
# as a debugger and act with those permissions.
signed=(-derivedDataPath build -allowProvisioningUpdates CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)

# Xcode registers every app it builds with Launch Services, and macOS may then open another copy (old code,
# or no permissions) whenever it launches Amainar by bundle ID: Quit & Reopen, Spotlight, login items.
# Only the signed Debug app stays registered.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
forget() { "$lsregister" -u "$PWD/$1/Build/Products/$config/Amainar.app" 2>/dev/null || true; }

signed_build() {
  [[ -f Local.xcconfig ]] || { echo "Put your Apple team ID in Local.xcconfig: see README › Building." >&2; exit 1; }
  xcodebuild "${common[@]}" "${signed[@]}" "$@" build
}

# Xcode fills in the String Catalog as it builds; xcodebuild doesn't, so add Copy.swift's new strings here.
sync_strings() {
  xcrun xcstringstool sync Amainar/Resources/Localizable.xcstrings \
    --stringsdata "$1"/Build/Intermediates.noindex/Amainar.build/Debug/Amainar.build/Objects-normal/*/*.stringsdata
}

case "${1:-}" in
  --adhoc) trap 'forget build/adhoc' EXIT; xcodebuild "${common[@]}" "${adhoc[@]}" build; sync_strings build/adhoc ;;
  --test)  trap 'forget build/adhoc' EXIT; xcodebuild "${common[@]}" "${adhoc[@]}" test; sync_strings build/adhoc ;;
  --analyze)
    # The analyzer needs every file in the log: a clean build, tests included.
    trap 'forget build/adhoc' EXIT
    mkdir -p build
    xcodebuild "${common[@]}" "${adhoc[@]}" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES clean build-for-testing \
      | tee build/analyze.log
    swiftlint analyze --strict --compiler-log-path build/analyze.log
    scripts/analyzed.sh --record ;;
  --release)
    trap 'forget build' EXIT
    # Apple's timestamp keeps the signature valid after the certificate expires.
    signed_build OTHER_CODE_SIGN_FLAGS=--timestamp
    app=build/Build/Products/Release/Amainar.app
    zip=build/Amainar-$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist").zip
    rm -f "$zip"
    ditto -c -k --keepParent "$app" "$zip"
    echo "$zip" ;;
  *) signed_build; sync_strings build ;;
esac

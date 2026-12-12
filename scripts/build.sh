#!/bin/zsh
# Regenerates the Xcode project and builds Pausa (Debug) into ./build/Build/Products/Debug/Pausa.app.
# Usage: scripts/build.sh            -> signed with DEVELOPMENT_TEAM from project.yml
#        scripts/build.sh --adhoc    -> ad-hoc signed (compile checks only; macOS will forget permissions)
#        scripts/build.sh --test     -> run unit tests (ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet

common=(-project Pausa.xcodeproj -scheme Pausa -configuration Debug -destination "platform=macOS")
# Ad-hoc builds go to their own folder so they never replace the signed app in ./build,
# which macOS has granted permissions to (and may have as a login item).
adhoc=(-derivedDataPath build/adhoc CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)

case "${1:-}" in
  --adhoc) xcodebuild "${common[@]}" "${adhoc[@]}" build ;;
  --test)  xcodebuild "${common[@]}" "${adhoc[@]}" test ;;
  *)       xcodebuild "${common[@]}" -derivedDataPath build -allowProvisioningUpdates build ;;
esac

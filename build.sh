#!/bin/bash
# Builds Horizon.app into ./build.
#   ./build.sh             build for this Mac
#   ./build.sh --install   build, put it in /Applications and open it
#   ./build.sh --release   build for Apple silicon and Intel, and zip it for sharing
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Horizon.app
MACOS=15.0
HOST="$(uname -m)"
ARCHS=("$HOST")
[[ "${1:-}" == "--release" ]] && ARCHS=(arm64 x86_64)

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Swift is missing. Install Apple's command line tools with: xcode-select --install" >&2
  exit 1
fi

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

JOBS=()
for arch in "${ARCHS[@]}"; do
  xcrun swiftc -O -parse-as-library -target "$arch-apple-macosx$MACOS" Sources/*.swift -o "build/Horizon-$arch" &
  JOBS+=($!)
done
xcrun swiftc -parse-as-library -target "$HOST-apple-macosx$MACOS" Sources/HorizonScene.swift Resources/make-icon.swift -o build/make-icon &
JOBS+=($!)
for job in "${JOBS[@]}"; do wait "$job"; done

lipo -create "${ARCHS[@]/#/build/Horizon-}" -output "$APP/Contents/MacOS/Horizon"
build/make-icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP (${ARCHS[*]})"

case "${1:-}" in
--install)
  osascript -e 'if application id "local.horizon.breaks" is running then tell application id "local.horizon.breaks" to quit' 2>/dev/null || true
  for _ in {1..50}; do   # wait for the old copy to finish quitting
    pgrep -qf /Applications/Horizon.app/Contents/MacOS/Horizon || break
    sleep 0.1
  done
  rm -rf /Applications/Horizon.app
  cp -R "$APP" /Applications/
  open /Applications/Horizon.app
  echo "Installed in /Applications and opened"
  ;;
--release)
  ditto -c -k --norsrc --keepParent "$APP" build/Horizon.zip
  echo "Zipped build/Horizon.zip"
  ;;
esac

#!/bin/bash
# Builds Horizon.app into ./build. With --install, also puts it in /Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Horizon.app
TARGET="$(uname -m)-apple-macosx15.0"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun swiftc -O -parse-as-library -target "$TARGET" Sources/*.swift -o "$APP/Contents/MacOS/Horizon" &
APP_BUILD=$!
xcrun swiftc -parse-as-library -target "$TARGET" Sources/HorizonScene.swift Resources/make-icon.swift -o build/make-icon
wait "$APP_BUILD"
build/make-icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  osascript -e 'if application id "local.horizon.breaks" is running then tell application id "local.horizon.breaks" to quit' 2>/dev/null || true
  for _ in {1..50}; do   # wait for the old copy to finish quitting
    pgrep -qf /Applications/Horizon.app/Contents/MacOS/Horizon || break
    sleep 0.1
  done
  rm -rf /Applications/Horizon.app
  cp -R "$APP" /Applications/
  open /Applications/Horizon.app
  echo "Installed in /Applications and opened"
fi

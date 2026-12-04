#!/bin/bash
# Собирает приложение для симулятора, запускает, просит его отрисовать экраны
# нового UI и вытаскивает PNG из контейнера. Запускать на Mac:
#
#   ./Scripts/run-screens.sh
#
# Нужен Xcode 26+ и хотя бы один установленный iOS-симулятор.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -f project.yml ]; then
    command -v xcodegen >/dev/null || brew install xcodegen
    xcodegen generate
fi

DEVICE_NAME="${DEVICE_NAME:-iPhone 16e}"
BUNDLE_ID="com.swingmusic.app"
PROJECT="SwingMusicApp.xcodeproj"
SCHEME="SwingMusicApp"

echo "==> simulator: $DEVICE_NAME"
xcrun simctl boot "$DEVICE_NAME" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE_NAME" -b >/dev/null 2>&1 || true

echo "==> build"
xcodebuild build \
    -project "$PROJECT" -scheme "$SCHEME" \
    -destination "id=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
for runtime,devs in d.items():
    for dev in devs:
        if dev.get('name')=='$DEVICE_NAME' and dev.get('isAvailable'):
            print(dev['udid']); raise SystemExit
")" \
    -derivedDataPath build \
    CODE_SIGNING_ALLOWED=NO | tail -5

APP="build/Build/Products/Debug-iphonesimulator/Swing Music Client.app"
[ -d "$APP" ] || { echo "app not found at $APP"; exit 1; }

echo "==> install & launch"
xcrun simctl install "$DEVICE_NAME" "$APP"
xcrun simctl launch "$DEVICE_NAME" "$BUNDLE_ID" -captureYMScreens YES || true
sleep 12

echo "==> pull screenshots"
DEST="$(pwd)/screens"
rm -rf "$DEST"; mkdir -p "$DEST"
CONTAINER=$(xcrun simctl get_app_container "$DEVICE_NAME" "$BUNDLE_ID" data)
cp -f "$CONTAINER/Documents/ym-screens/"*.png "$DEST/" 2>/dev/null || echo "no screens yet"
ls -la "$DEST"
echo "==> готово: $DEST"

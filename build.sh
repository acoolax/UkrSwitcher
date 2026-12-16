#!/bin/bash
set -euo pipefail

APP_NAME="UkrSwitcher"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "🔨 Збірка ${APP_NAME}.app..."

if ! command -v swiftc >/dev/null 2>&1; then
    echo "❌ Не знайдено swiftc. Встановіть Xcode Command Line Tools командою:"
    echo "   xcode-select --install"
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR/sounds"

swiftc -O \
    -framework Cocoa \
    -framework Carbon \
    -framework ApplicationServices \
    "$SCRIPT_DIR/Sources/Settings.swift" \
    "$SCRIPT_DIR/Sources/SoundManager.swift" \
    "$SCRIPT_DIR/Sources/LayoutManager.swift" \
    "$SCRIPT_DIR/Sources/LanguageDetector.swift" \
    "$SCRIPT_DIR/Sources/KeyboardMonitor.swift" \
    "$SCRIPT_DIR/Sources/PreferencesWindow.swift" \
    "$SCRIPT_DIR/Sources/AppDelegate.swift" \
    "$SCRIPT_DIR/Sources/main.swift" \
    -o "$MACOS_DIR/$APP_NAME"

cp "$SCRIPT_DIR/Info.plist" "$CONTENTS/Info.plist"
cp "$SCRIPT_DIR/Resources/sounds/"*.wav "$RESOURCES_DIR/sounds/"

# Convert AppIcon.png to AppIcon.icns using built-in macOS tools
ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
SRC_PNG="$SCRIPT_DIR/Resources/AppIcon.png"
if [ -f "$SRC_PNG" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
    sips -z 16 16     "$SRC_PNG" --out "$ICONSET/icon_16x16.png" >/dev/null
    sips -z 32 32     "$SRC_PNG" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
    sips -z 32 32     "$SRC_PNG" --out "$ICONSET/icon_32x32.png" >/dev/null
    sips -z 64 64     "$SRC_PNG" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
    sips -z 128 128   "$SRC_PNG" --out "$ICONSET/icon_128x128.png" >/dev/null
    sips -z 256 256   "$SRC_PNG" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
    sips -z 256 256   "$SRC_PNG" --out "$ICONSET/icon_256x256.png" >/dev/null
    sips -z 512 512   "$SRC_PNG" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
    sips -z 512 512   "$SRC_PNG" --out "$ICONSET/icon_512x512.png" >/dev/null
    cp "$SRC_PNG"     "$ICONSET/icon_512x512@2x.png"
    iconutil -c icns "$ICONSET" -o "$RESOURCES_DIR/AppIcon.icns"
    rm -rf "$ICONSET"
fi

codesign --force --deep --sign - "$APP_BUNDLE"
tccutil reset Accessibility com.ukrswitcher.app >/dev/null 2>&1 || true

echo "✅ Готово: $APP_BUNDLE"
echo ""
echo "Щоб встановити у Програми та запустити:"
echo "  cp -R \"$APP_BUNDLE\" /Applications/"
echo "  open /Applications/${APP_NAME}.app"

#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Apple Music 音乐信息订正"
APP_DIR="$ROOT_DIR/$APP_NAME.app"
DMG_PATH="$ROOT_DIR/$APP_NAME.dmg"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

if [[ -z "${SDKROOT:-}" ]]; then
  export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
fi
export CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.build/module-cache"
export SWIFT_MODULE_CACHE_PATH="$ROOT_DIR/.build/swift-module-cache"
swift build \
  --package-path "$ROOT_DIR" \
  --scratch-path "$ROOT_DIR/.build" \
  -c release \
  --disable-sandbox

rm -rf "$APP_DIR"
mkdir -p "$MACOS" "$RESOURCES"
cp "$ROOT_DIR/.build/release/AppleMusicMetadataFixer" "$MACOS/"
cp "$ROOT_DIR/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT_DIR/Sources/AppleMusicMetadataFixer/Resources/"*.js "$RESOURCES/"
cp "$ROOT_DIR/Sources/AppleMusicMetadataFixer/Resources/"*.json "$RESOURCES/"
cp "$ROOT_DIR/Sources/AppleMusicMetadataFixer/Resources/"*.icns "$RESOURCES/"

codesign --force --deep --sign - "$APP_DIR" >/dev/null

if [[ "${BUILD_DMG:-0}" == "1" ]]; then
  STAGE_DIR="$(mktemp -d)"
  trap 'rm -rf "$STAGE_DIR"' EXIT
  ditto "$APP_DIR" "$STAGE_DIR/$APP_NAME.app"
  ln -s /Applications "$STAGE_DIR/Applications"
  rm -f "$DMG_PATH"
  hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null
  echo "Packaged DMG: $DMG_PATH"
fi

if [[ "${INSTALL_TO_APPLICATIONS:-0}" == "1" && -w "/Applications" ]]; then
  pkill -x "AppleMusicMetadataFixer" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP_DIR" "/Applications/$APP_NAME.app"
  echo "Built & Installed: /Applications/$APP_NAME.app"
else
  echo "$APP_DIR"
fi

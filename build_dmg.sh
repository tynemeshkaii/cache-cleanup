#!/bin/bash
set -euo pipefail

APP_NAME="MacCacheCleaner"
BUNDLE_ID="com.pesnya.maccachecleaner"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_METADATA_FILE="$ROOT_DIR/Sources/MacCacheCleaner/AppMetadata.swift"
SOURCE_VERSION="$(sed -n 's/.*marketingVersion = \"\\([^\"]*\\)\".*/\\1/p' "$APP_METADATA_FILE" | head -n 1)"
VERSION="${1:-$SOURCE_VERSION}"
RELEASE_BIN="$ROOT_DIR/.build/$(uname -m)-apple-macosx/release/$APP_NAME"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
DMG_STAGE="$DIST_DIR/dmg_stage"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}.dmg"
VOL_NAME="$APP_NAME Installer"

if [[ -z "$SOURCE_VERSION" ]]; then
  echo "Unable to read marketingVersion from: $APP_METADATA_FILE"
  exit 1
fi

if [[ $# -gt 0 && "$VERSION" != "$SOURCE_VERSION" ]]; then
  echo "Version mismatch: build_dmg.sh argument '$VERSION' does not match AppMetadata.marketingVersion '$SOURCE_VERSION'"
  echo "Update Sources/MacCacheCleaner/AppMetadata.swift instead of overriding the package version."
  exit 1
fi

if [[ ! -x "$RELEASE_BIN" ]]; then
  echo "Release binary not found: $RELEASE_BIN"
  echo "Run: swift build -c release"
  exit 1
fi

rm -rf "$APP_BUNDLE" "$DMG_STAGE" "$DMG_PATH"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$DMG_STAGE"

cp "$RELEASE_BIN" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ru</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSDesktopFolderUsageDescription</key>
    <string>MacCacheCleaner анализирует файлы на Рабочем столе при очистке Корзины.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>MacCacheCleaner может очищать временные файлы из папки Загрузок.</string>
    <key>NSRemovableVolumesUsageDescription</key>
    <string>MacCacheCleaner очищает Корзину на подключённых внешних дисках.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>MacCacheCleaner сохраняет JSON-отчёты об операции перед очисткой.</string>
</dict>
</plist>
PLIST

printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

plutil -lint "$CONTENTS_DIR/Info.plist" >/dev/null

codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

rm -rf "$DMG_STAGE"

echo "DMG created: $DMG_PATH"

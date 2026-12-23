#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA="$(mktemp -d "$ROOT_DIR/.derived.XXXXXXXX")"
trap 'rm -rf "$DERIVED_DATA"' EXIT
DIST_DIR="$ROOT_DIR/dist"
BUILT_APP="$DERIVED_DATA/Build/Products/Release/FolderPeek.app"
APP_BUNDLE="$DIST_DIR/文件夹预览.app"
EXTENSION_BUNDLE="$APP_BUNDLE/Contents/PlugIns/FolderPeekPreview.appex"

rm -rf "$APP_BUNDLE"
mkdir -p "$DIST_DIR"

xcodebuild \
  -quiet \
  -project "$ROOT_DIR/FolderPeek.xcodeproj" \
  -scheme FolderPeek \
  -configuration Release \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO \
  build

if [[ ! -d "$BUILT_APP" ]]; then
  echo "Built app not found: $BUILT_APP" >&2
  exit 1
fi

ditto "$BUILT_APP" "$APP_BUNDLE"

codesign \
  --force \
  --sign - \
  --entitlements "$ROOT_DIR/FolderPeekPreview/FolderPeekPreview.entitlements" \
  "$EXTENSION_BUNDLE"

codesign \
  --force \
  --sign - \
  --entitlements "$ROOT_DIR/FolderPeek/FolderPeek.entitlements" \
  "$APP_BUNDLE"

codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
plutil -lint "$EXTENSION_BUNDLE/Contents/Info.plist" >/dev/null

SUPPORTED_TYPE="$(plutil -extract NSExtension.NSExtensionAttributes.QLSupportedContentTypes.0 raw -o - "$EXTENSION_BUNDLE/Contents/Info.plist")"
if [[ "$SUPPORTED_TYPE" != "public.folder" ]]; then
  echo "Unexpected Quick Look type: $SUPPORTED_TYPE" >&2
  exit 1
fi

if [[ "$(plutil -extract LSUIElement raw -o - "$APP_BUNDLE/Contents/Info.plist")" != "true" ]]; then
  echo "The host app must be an LSUIElement menu-bar agent" >&2
  exit 1
fi

if [[ "$(plutil -extract LSMultipleInstancesProhibited raw -o - "$APP_BUNDLE/Contents/Info.plist")" != "true" ]]; then
  echo "The host app must prohibit multiple instances" >&2
  exit 1
fi

if codesign -d --entitlements :- "$EXTENSION_BUNDLE" 2>&1 | grep -q 'com.apple.security.network'; then
  echo "The preview extension must not contain network entitlements" >&2
  exit 1
fi

echo "$APP_BUNDLE"

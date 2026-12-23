#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$(mktemp -d "$ROOT_DIR/.tests.XXXXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
FIXTURE_DIR="$ROOT_DIR/Tests/Fixtures/xlsx"
TEST_WORKBOOK="$BUILD_DIR/test.xlsx"
TEST_BINARY="$BUILD_DIR/FolderPeekSpreadsheetTests"

mkdir -p "$BUILD_DIR"

(
  cd "$FIXTURE_DIR"
  /usr/bin/zip -q -r "$TEST_WORKBOOK" .
)

xcrun swiftc \
  -parse-as-library \
  -target arm64-apple-macos14.0 \
  "$ROOT_DIR/FolderPeekPreview/ZIPArchiveReader.swift" \
  "$ROOT_DIR/FolderPeekPreview/SpreadsheetPreview.swift" \
  "$ROOT_DIR/Tests/SpreadsheetTestsMain.swift" \
  -framework AppKit \
  -larchive \
  -o "$TEST_BINARY"

"$TEST_BINARY" "$TEST_WORKBOOK"

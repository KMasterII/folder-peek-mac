#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$(mktemp -d "$ROOT_DIR/.tests.XXXXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
TEST_BINARY="$BUILD_DIR/FolderPeekCoreTests"

mkdir -p "$BUILD_DIR"

xcrun swiftc \
  -parse-as-library \
  -target arm64-apple-macos14.0 \
  "$ROOT_DIR/FolderPeekPreview/FolderModels.swift" \
  "$ROOT_DIR/FolderPeekPreview/DirectorySnapshotLoader.swift" \
  "$ROOT_DIR/Tests/CoreTestsMain.swift" \
  -framework UniformTypeIdentifiers \
  -o "$TEST_BINARY"

"$TEST_BINARY"


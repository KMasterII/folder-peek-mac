#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$(mktemp -d "$ROOT_DIR/.tests.XXXXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
TEST_BINARY="$BUILD_DIR/FolderPeekInteractionTests"

mkdir -p "$BUILD_DIR"

xcrun swiftc \
  -parse-as-library \
  -target arm64-apple-macos14.0 \
  "$ROOT_DIR/FolderPeekPreview/FolderModels.swift" \
  "$ROOT_DIR/FolderPeekPreview/DirectorySnapshotLoader.swift" \
  "$ROOT_DIR/FolderPeekPreview/SystemBackgroundView.swift" \
  "$ROOT_DIR/FolderPeekPreview/PreviewStateView.swift" \
  "$ROOT_DIR/FolderPeekPreview/ZIPArchiveReader.swift" \
  "$ROOT_DIR/FolderPeekPreview/SpreadsheetPreview.swift" \
  "$ROOT_DIR/FolderPeekPreview/DetailPaneView.swift" \
  "$ROOT_DIR/FolderPeekPreview/KeyboardOutlineView.swift" \
  "$ROOT_DIR/FolderPeekPreview/PreviewKeyboardSession.swift" \
  "$ROOT_DIR/FolderPeekPreview/PreviewViewController.swift" \
  "$ROOT_DIR/Tests/InteractionTestsMain.swift" \
  -framework AppKit \
  -framework PDFKit \
  -framework Quartz \
  -framework UniformTypeIdentifiers \
  -larchive \
  -o "$TEST_BINARY"

"$TEST_BINARY"

#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/MediaRemoteAdapter.m"
PLIST="$DIR/Info.plist"
OUT_FW="$DIR/MediaRemoteAdapter.framework"
VER_DIR="$OUT_FW/Versions/A"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Building universal MediaRemoteAdapter.framework (arm64 + x86_64)..."

clang -fobjc-arc -O2 -Wall -Wextra -Werror \
  -arch arm64 -mmacosx-version-min=15.1 \
  -dynamiclib \
  -install_name "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
  -framework Foundation -framework CoreFoundation \
  -o "$TMP_DIR/MediaRemoteAdapter-arm64" \
  "$SRC"

clang -fobjc-arc -O2 -Wall -Wextra -Werror \
  -arch x86_64 -mmacosx-version-min=15.1 \
  -dynamiclib \
  -install_name "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
  -framework Foundation -framework CoreFoundation \
  -o "$TMP_DIR/MediaRemoteAdapter-x86_64" \
  "$SRC"

rm -rf "$OUT_FW"
mkdir -p "$VER_DIR/Resources"

lipo -create \
  "$TMP_DIR/MediaRemoteAdapter-arm64" \
  "$TMP_DIR/MediaRemoteAdapter-x86_64" \
  -output "$VER_DIR/MediaRemoteAdapter"

cp "$PLIST" "$VER_DIR/Resources/Info.plist"

ln -s A "$OUT_FW/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$OUT_FW/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$OUT_FW/Resources"

# Ad-hoc sign locally; Xcode CodeSignOnCopy re-signs for release builds.
codesign --force --sign - "$OUT_FW"
codesign --verify --strict "$OUT_FW"

echo "Built $OUT_FW"
lipo -info "$VER_DIR/MediaRemoteAdapter"

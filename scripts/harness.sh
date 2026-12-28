#!/bin/sh
# Builds Jerox in test mode and runs one scripted check on the notch with sample content.
#   scripts/harness.sh build
#   scripts/harness.sh measure|tabs|shots|windows|settings|extras|circle|site|tour <out folder> [label] [solid|glass] [screen index]
# Uses its own bundle ID, and a home folder inside build/, so it does not touch the installed Jerox.
set -eu
cd "$(dirname "$0")/.."
ROOT=$PWD
APP="${JX3_APP:-$ROOT/build/Harness/Build/Products/Release/Jerox.app}"

if [ "${1:-}" = build ]; then
  exec xcodebuild -project Jerox.xcodeproj -scheme Jerox -configuration Release -quiet \
    -derivedDataPath build/Harness CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES ARCHS=arm64 \
    PRODUCT_BUNDLE_IDENTIFIER=com.jxngrx.jerox.jx3 \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS=JEROX_HARNESS build
fi

MODE=$1; mkdir -p "$2"; OUT=$(cd "$2" && pwd)
LABEL=${3:-$MODE}; STYLE="Solid"; [ "${4:-solid}" = glass ] && STYLE="Liquid Glass"
FAKE_HOME="${JX3_HOME:-$ROOT/build/harness-home}"  # one home per run, for runs side by side
mkdir -p "$FAKE_HOME/Library/Preferences"
SAMPLES="$FAKE_HOME/samples"
if [ "$MODE" = extras ]; then   # invented files to load into the tools; needs ffmpeg
  mkdir -p "$SAMPLES" "$OUT/tools-loaded"
  echo "Example text." > "$SAMPLES/Example.txt"
  ffmpeg -loglevel error -y -f lavfi -i testsrc=size=640x360 -frames:v 1 "$SAMPLES/Example.png"
  ffmpeg -loglevel error -y -f lavfi -i testsrc=size=640x360:duration=3 -f lavfi -i sine=duration=3 -pix_fmt yuv420p "$SAMPLES/Example.mp4"
  sips -s format pdf "$SAMPLES/Example.png" --out "$SAMPLES/Example.pdf" >/dev/null
fi
env JX3_SAMPLES="$SAMPLES" CFFIXED_USER_HOME="$FAKE_HOME" JX3_MODE="$MODE" JX3_OUT="$OUT" JX3_LABEL="$LABEL" JX3_SCREEN="${5:-0}" \
  caffeinate -d "$APP/Contents/MacOS/Jerox" -notchSurfaceStyle "$STYLE" -notchHaptics NO

#!/bin/bash
# Builds the downloadable features into build/packs: one zip per feature and processor, plus packs.json.
#   ARCHS          "arm64 x86_64" for a release; this Mac's processor by default
#   SIGN_IDENTITY  Developer ID for a release; ad-hoc by default
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="$PWD/build/packs"
ARCHS="${ARCHS:-$(uname -m)}"
IDENTITY="${SIGN_IDENTITY:--}"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
INTERFACE="$(sed -n 's/^let packInterface = //p' Jerox/Packs/PackInterface.swift)"
T=Jerox/Tools
SHARED="Packs/PackMain.swift Jerox/Packs/PackInterface.swift $T/ToolCatalog.swift Jerox/DesignSystem/GlassComponents.swift Jerox/DesignSystem/JeroxTheme.swift"
mkdir -p "$OUT"

# App sources each pack compiles for itself, besides its own folder.
extra() {
  case $1 in
    image) echo $T/ImageEngine.swift ;;
    pdf) echo $T/PDFEngine.swift $T/ImageEngine.swift Jerox/ScreenText/ScreenTextViews.swift Jerox/ScreenText/ScreenTextLayout.swift ;;
    screenQR) echo $T/ScreenQREngine.swift $T/ImageEngine.swift $T/ColorDesignEngine.swift Jerox/Clipboard/Clip.swift Jerox/ScreenText/ScreenTextViews.swift Jerox/ScreenText/ScreenTextLayout.swift ;;
    media) echo $T/MediaEngine.swift $T/ImageEngine.swift Jerox/Dictation/Transcript.swift ;;
    text) echo $T/TextToolsEngine.swift Jerox/Rephrase/RephrasePrompts.swift Jerox/Clipboard/PasteTransforms.swift ;;
    developer) echo $T/DevCryptoEngine.swift $T/TextToolsEngine.swift Jerox/Clipboard/PasteTransforms.swift ;;
    color) echo $T/ColorDesignEngine.swift $T/ScreenQREngine.swift Jerox/Clipboard/Clip.swift ;;
    resources) echo $T/ResourcesLibrary.swift Jerox/Clipboard/Clip.swift ;;
    finance) echo Jerox/Notch/NotchStyle.swift ;;
  esac
}

sign() {
  if [ "$IDENTITY" = - ]; then codesign --force --sign - "$1" 2>/dev/null
  else codesign --force --sign "$IDENTITY" --options runtime --timestamp "$1"; fi
}

build() {
  local id=$1 arch=$2 zip="$OUT/$1-$2.zip" work="$OUT/$2" sources
  local bundle="$work/$id.bundle"
  sources="$(find "Packs/$id" -type f) $(extra "$id")"
  case $id in llama|whisper) ;; *) sources="$sources $SHARED" ;; esac
  # Debug: skip what has not changed.
  if [ "$IDENTITY" = - ] && [ -f "$zip" ] && [ -z "$(find $sources scripts/packs.sh -newer "$zip")" ]; then return; fi

  rm -rf "${bundle:?}"
  mkdir -p "$bundle/Contents/MacOS"
  local binary="$bundle/Contents/MacOS/$id" target="$arch-apple-macos15.1" principal=""
  case $id in
    llama|whisper)
      local from="Vendor/$id.xcframework/macos-arm64_x86_64"
      mkdir -p "$bundle/Contents/Frameworks"
      cp -R "$from/$id.framework" "$bundle/Contents/Frameworks/"
      local inner="$bundle/Contents/Frameworks/$id.framework"
      rm -rf "${inner:?}/Headers" "${inner:?}/Modules" "${inner:?}/Versions/A/Headers" "${inner:?}/Versions/A/Modules"
      lipo "$from/$id.framework/$id" -thin "$arch" -output "$inner/Versions/A/$id"
      strip -x "$inner/Versions/A/$id" 2>/dev/null
      sign "$inner"
      xcrun clang -O2 -dynamiclib -target "$target" -isysroot "$SDK" -F "$from" -framework "$id" \
        -Wl,-rpath,@loader_path/../Frameworks -install_name "@rpath/$id" "Packs/$id"/*.c -o "$binary"
      ;;
    *)
      principal="<key>NSPrincipalClass</key><string>JeroxPack_$id.PackMain</string>"
      xcrun swiftc -O -whole-module-optimization -parse-as-library -emit-library -swift-version 5 -suppress-warnings \
        -sdk "$SDK" -target "$target" -module-name "JeroxPack_$id" -Xlinker -dead_strip \
        -Xlinker -install_name -Xlinker "@rpath/$id" -file-prefix-map "$PWD=." \
        $(printf '%s\n' $sources | grep '\.swift$') -o "$binary"
      rm -f "$bundle/Contents/MacOS/"*.swiftmodule "$bundle/Contents/MacOS/"*.swiftdoc "$bundle/Contents/MacOS/"*.abi.json "$bundle/Contents/MacOS/"*.swiftsourceinfo
      ;;
  esac
  strip -x "$binary" 2>/dev/null
  cat > "$bundle/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.jxngrx.jerox.pack.$id</string>
<key>CFBundleExecutable</key><string>$id</string>
<key>CFBundlePackageType</key><string>BNDL</string>
<key>JeroxPackInterface</key><integer>$INTERFACE</integer>
$principal
</dict></plist>
EOF
  sign "$bundle"
  rm -f "$zip"
  ditto -c -k --keepParent "$bundle" "$zip"
}

IDS="$(find Packs -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)"
JOBS=()
for arch in $ARCHS; do for id in $IDS; do
  build "$id" "$arch" &
  JOBS+=($!)
  # Three compilers at a time.
  if [ ${#JOBS[@]} -ge 3 ]; then wait "${JOBS[0]}"; JOBS=("${JOBS[@]:1}"); fi
done; done
for job in ${JOBS[@]+"${JOBS[@]}"}; do wait "$job"; done

{
  printf '{"interface":%s,"packs":{' "$INTERFACE"
  comma=""
  for id in $IDS; do
    printf '%s"%s":{' "$comma" "$id"; comma=","; inner=""
    for arch in $ARCHS; do
      zip="$OUT/$id-$arch.zip"
      printf '%s"%s":{"file":"%s","bytes":%s,"sha256":"%s"}' "$inner" "$arch" "$id-$arch.zip" "$(stat -f%z "$zip")" "$(shasum -a 256 "$zip" | cut -d' ' -f1)"
      inner=","
    done
    printf '}'
  done
  printf '}}\n'
} > "$OUT/packs.json"

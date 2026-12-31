#!/bin/bash
# Baut Flimmer.app für macOS 13+ (Apple Silicon + Intel). Nötig sind nur die Xcode Command Line Tools.
# Aufruf: ./build.sh   →   build/Flimmer.app
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Flimmer.app
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

PIDS=()
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library -target "$ARCH-apple-macos13.0" Sources/*.swift -o "build/obj/Flimmer-$ARCH" &
  PIDS+=($!)
done
for P in "${PIDS[@]}"; do wait "$P"; done
lipo -create build/obj/Flimmer-arm64 build/obj/Flimmer-x86_64 -output "$APP/Contents/MacOS/Flimmer"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/*.metal "$APP/Contents/Resources/"

# Die App zeichnet ihr Symbol selbst
ICONSET=build/obj/AppIcon.iconset
mkdir -p "$ICONSET"
"$APP/Contents/MacOS/Flimmer" --icon build/obj/icon.png
for S in 16 32 128 256 512; do
  sips -z $S $S build/obj/icon.png --out "$ICONSET/icon_${S}x${S}.png" >/dev/null
  sips -z $((S*2)) $((S*2)) build/obj/icon.png --out "$ICONSET/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

xattr -cr "$APP"
codesign --force --sign - "$APP"          # Ad-hoc-Signatur, läuft auf diesem Mac
rm -rf build/obj
echo "Fertig: $(pwd)/$APP"

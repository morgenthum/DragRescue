#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
work=$(mktemp -d build/.dragrescue.XXXXXX)
trap 'rm -rf "$work"' EXIT
app="$work/DragRescue.app"
icons="$work/DragRescue.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
plutil -lint Info.plist Resources/*.lproj/*.strings
cp -R Resources/*.lproj "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"

sips -s format png Resources/DragRescue.svg --out "$work/DragRescue.png" >/dev/null
for size in 16 32 128 256 512; do
  name="$icons/icon_${size}x${size}"
  sips -Z "$size" "$work/DragRescue.png" --out "$name.png" >/dev/null
  sips -Z "$((size * 2))" "$work/DragRescue.png" --out "$name@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/DragRescue.icns"

swiftc -swift-version 5 -O Sources/*.swift -o "$app/Contents/MacOS/DragRescue"
if [ -n "${DEVELOPER_ID_APPLICATION:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID_APPLICATION" "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"

# Keep the previous build intact until the new bundle has passed verification.
if [ -d build/DragRescue.app ]; then
  mv build/DragRescue.app "$work/previous.app"
fi
if ! mv "$app" build/DragRescue.app; then
  if [ -d "$work/previous.app" ]; then mv "$work/previous.app" build/DragRescue.app; fi
  exit 1
fi
mv "$work/DragRescue.png" build/DragRescue.png

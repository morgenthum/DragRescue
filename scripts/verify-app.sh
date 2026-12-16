#!/bin/sh
# Inspect a bundle without launching it or requesting Accessibility permissions.
set -eu
cd "$(dirname "$0")/.."
app=${1:-build/DragRescue.app}
contents="$app/Contents"
codesign --verify --strict "$app"
cmp Info.plist "$contents/Info.plist"
test -x "$contents/MacOS/DragRescue"
for file in Resources/*.lproj/*.strings; do
  cmp "$file" "$contents/$file"
done
icon=$(plutil -extract CFBundleIconFile raw "$contents/Info.plist")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
iconutil -c iconset "$contents/Resources/$icon" -o "$work/check.iconset"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=''
    if [ "$scale" = 2 ]; then suffix='@2x'; fi
    png="$work/check.iconset/icon_${size}x${size}${suffix}.png"
    pixels=$((size * scale))
    test -s "$png"
    info=$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$png")
    echo "$info" | grep -q "pixelWidth: $pixels$"
    echo "$info" | grep -q "pixelHeight: $pixels$"
    echo "$info" | grep -q 'hasAlpha: yes'
  done
done
echo 'Verified signature, metadata, localizations and all 10 icon representations.'

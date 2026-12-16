#!/bin/sh
# Build exactly HEAD. No push, tag or GitHub release. Only --notarize submits to Apple.
set -eu
cd "$(dirname "$0")/.."
case "${1:-}" in
  '') channel=candidate ;;
  --notarize) channel=notarized ;;
  *) echo "Usage: $0 [--notarize]" >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || exit 2
: "${DEVELOPER_ID_APPLICATION:?Set DEVELOPER_ID_APPLICATION to a Developer ID Application identity}"
if [ "$channel" = notarized ]; then
  : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool Keychain profile}"
fi
if [ -n "$(git status --porcelain --untracked-files=normal)" ]; then
  echo 'Commit the release sources first. The package is built from HEAD.' >&2
  exit 1
fi

root=$PWD
revision=$(git rev-parse --verify HEAD)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/src" "$work/files" "$work/check"
git archive --format=tar -o "$work/source.tar" "$revision"
tar -xf "$work/source.tar" -C "$work/src"
cd "$work/src"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
notes="releases/v$version.md"
test -s "$notes" || { echo "Missing $notes" >&2; exit 1; }
./test.sh
./build.sh
app=build/DragRescue.app
./scripts/verify-app.sh "$app"
signature=$(codesign -dv --verbose=4 "$app" 2>&1)
echo "$signature" | grep -q '^Authority=Developer ID Application:'
echo "$signature" | grep -q '^Timestamp='
echo "$signature" | grep -q 'flags=.*(runtime)'
arch=$(lipo -archs "$app/Contents/MacOS/DragRescue")
[ "$arch" = arm64 ] || { echo "Expected arm64, got $arch" >&2; exit 1; }

if [ "$channel" = notarized ]; then
  ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submission.zip"
  xcrun notarytool submit "$work/submission.zip" --keychain-profile "$NOTARY_PROFILE" \
    --wait --output-format plist > "$work/submission.plist"
  plutil -p "$work/submission.plist"
  [ "$(plutil -extract status raw "$work/submission.plist")" = Accepted ] || exit 1
  xcrun stapler staple "$app"
fi

# Ship the license choice alongside the app without modifying its signature.
name="DragRescue-$version-$build-$arch"
folder="$work/$name"
mkdir "$folder"
ditto "$app" "$folder/DragRescue.app"
cp LICENSE LICENSE-MIT LICENSE-APACHE "$folder/"
ditto -c -k --keepParent --sequesterRsrc "$folder" "$work/files/$name.zip"
ditto -x -k "$work/files/$name.zip" "$work/check"
extracted="$work/check/$name"
./scripts/verify-app.sh "$extracted/DragRescue.app"
for file in LICENSE LICENSE-MIT LICENSE-APACHE; do
  cmp "$file" "$extracted/$file"
done
if [ "$channel" = notarized ]; then
  xcrun stapler validate "$extracted/DragRescue.app"
  spctl --assess --type execute --verbose "$extracted/DragRescue.app"
fi
cp "$notes" "$work/files/RELEASE-NOTES.md"
cd "$work/files"
shasum -a 256 "$name.zip" > "$name.zip.sha256"
shasum -a 256 -c "$name.zip.sha256"
printf 'Commit %s\nChannel %s\n' "$revision" "$channel" > BUILD.txt
output="$root/dist/v$version/$channel"
mkdir -p "$output"
cp "$name.zip" "$name.zip.sha256" RELEASE-NOTES.md BUILD.txt "$output/"
echo "Verified $channel package for $revision in $output"

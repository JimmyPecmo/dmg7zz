#!/bin/bash
# Exercise the packaged helper and engine, without touching installed applications.
set -euo pipefail
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
ditto -x -k "$1" "$root"
cd "$root"
app="$root/dmg7zz.app"
res="$app/Contents/Resources"
codesign --verify --deep --strict "$app"
uname -m
"$res/7zz" -h > helper.txt
head -n 3 helper.txt
mkdir fixture ui home destination
echo dmg7zz > fixture/sample.txt
hdiutil create -quiet -fs HFS+ -volname Fixture -format UDZO -srcfolder fixture sample.dmg
"$res/7zz" x sample.dmg -oextracted
sample=$(find extracted -name sample.txt -type f -print -quit)
cmp fixture/sample.txt "$sample"
export HOME="$root/home" DMG_UI="$root/ui" DMG_DEST="$root/destination"
zsh -f "$res/engine.zsh" "$app" "$root/sample.dmg"
test "$(cat ui/result)" = 1
grep -F "No valid macOS application bundle" ui/error
test -z "$(ls -A destination)"

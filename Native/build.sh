#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
curl -fsSL https://github.com/JimmyPecmo/dmg7zz/releases/download/v1.3/dmg7zz.zip -o "$out/base.zip"
echo "6557376abd182b8d4d5bbd17ef2a04a59aca3e6a0a523f62867db9de1f046953  $out/base.zip" | shasum -a 256 -c -
ditto -x -k "$out/base.zip" "$out/base"
old=$(find "$out/base" -name document.wflow -print -quit)
test -f "$old"
app="$out/dmg7zz.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$res"
# Reuse only the pinned third-party distribution, never Automator resources or Finder metadata.
for name in 7zz License.txt readme.txt History.txt; do
  source_file="$(dirname "$old")/Resources/$name"
  test -f "$source_file" && test ! -L "$source_file" || exit 1
  cat "$source_file" > "$res/$name"
done
chmod +x "$res/7zz"
cat Native/engine.zsh > "$res/engine.zsh"
zsh -n "$res/engine.zsh"
mkdir "$out/App.iconset"
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" icon.png --out "$out/App.iconset/icon_${n}x${n}.png"
  sips -z "$((n*2))" "$((n*2))" icon.png --out "$out/App.iconset/icon_${n}x${n}@2x.png"
done
iconutil -c icns "$out/App.iconset" -o "$res/App.icns"
python3 - "$app/Contents/Info.plist" <<'PY'
import sys, plistlib
with open(sys.argv[1],'wb') as f:
    plistlib.dump(dict(CFBundleIdentifier='com.jimmypecmo.dmg7zz', CFBundleName='dmg7zz',
        CFBundleExecutable='dmg7zz', CFBundlePackageType='APPL', CFBundleVersion='200',
        CFBundleShortVersionString='2.0.0', CFBundleIconFile='App.icns',
        LSMinimumSystemVersion='13.0', NSPrincipalClass='NSApplication',
        CFBundleDocumentTypes=[dict(CFBundleTypeName='Disk Image',CFBundleTypeRole='Viewer',
        LSHandlerRank='Alternate',CFBundleTypeExtensions=['dmg'])]),f)
PY
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -target "$arch-apple-macos13.0" Native/*.swift -o "$out/$arch"
done
lipo -create "$out/arm64" "$out/x86_64" -output "$app/Contents/MacOS/dmg7zz"
lipo -info "$res/7zz"
codesign --force --sign - "$res/7zz"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$res/7zz" -h >/dev/null
ditto -c -k --norsrc --keepParent "$app" "${1:-$HOME/Downloads/dmg7zz-v2.0.zip}"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
app="$out/dmg7zz.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res"
fetch() {
  curl --fail --location --silent --show-error --retry 3 \
    "https://github.com/ip7z/7zip/releases/download/26.07/$1" -o "$out/$1"
  (cd "$out" && echo "$2  $1" | shasum -a 256 -c -)
}
fetch 7z2607-mac-x64.tar.xz 83490a0d33191e104116c885673b9f1174e78884e70d981dbdc513e027dac359
fetch 7z2607-mac.tar.xz c3278c141c50d4dbd3a6e884a88ef25802f1b64bdbdd49ee1525c180c58cf400
fetch 7z2607-src.tar.xz f1ed25ecc098873afa6de38ebc19c796920f43b28521cd93019a4141da9bebe7
for pkg in mac mac-x64; do
  mkdir "$out/$pkg"
  tar -xf "$out/7z2607-$pkg.tar.xz" -C "$out/$pkg"
  test -f "$out/$pkg/7zz"
  test -s "$out/$pkg/License.txt"
  cp "$out/$pkg/License.txt" "$res/7zip-$pkg-License.txt"
done
cp "$out/7z2607-src.tar.xz" LICENSE THIRD_PARTY.md Licenses/LGPL-2.1.txt "$res/"
lipo -create "$out/mac/7zz" "$out/mac-x64/7zz" -output "$res/7zz"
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
        CFBundleExecutable='dmg7zz', CFBundlePackageType='APPL', CFBundleVersion='201',
        CFBundleShortVersionString='2.0.1', CFBundleIconFile='App.icns',
        LSMinimumSystemVersion='13.0', NSPrincipalClass='NSApplication',
        CFBundleDocumentTypes=[dict(CFBundleTypeName='Disk Image',CFBundleTypeRole='Viewer',
        LSHandlerRank='Alternate',CFBundleTypeExtensions=['dmg'])]),f)
PY
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -target "$arch-apple-macos13.0" Native/*.swift -o "$out/$arch"
done
lipo -create "$out/arm64" "$out/x86_64" -output "$app/Contents/MacOS/dmg7zz"
lipo "$res/7zz" -verify_arch arm64 x86_64
lipo "$app/Contents/MacOS/dmg7zz" -verify_arch arm64 x86_64
codesign --force --sign - "$res/7zz"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$res/7zz" -h >/dev/null
archive="${1:-$HOME/Downloads/dmg7zz-v2.0.1-universal.zip}"
ditto -c -k --norsrc --keepParent "$app" "$out/release.zip"
python3 Native/check_archive.py "$out/release.zip"
cp "$out/release.zip" "$archive"

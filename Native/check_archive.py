"""Check the actual distributable, not the Actions wrapper."""
from pathlib import Path
from zipfile import ZipFile
import os, sys

root = "dmg7zz.app/Contents/"
resources = root + "Resources/"
required = {root + "MacOS/dmg7zz", root + "Info.plist"} | {
    resources + n for n in ("engine.zsh", "7zz", "7z2607-src.tar.xz", "App.icns",
    "7zip-mac-License.txt", "7zip-mac-x64-License.txt", "LGPL-2.1.txt", "LICENSE", "THIRD_PARTY.md")}
needles = ["/Users/", "/private/var/folders/", "/var/folders/", "/home/"]
for path in (Path.home(), Path.cwd(), Path(os.environ.get("TMPDIR", "/tmp"))):
    if len(str(path)) > 5:
        needles.append(str(path))
with ZipFile(sys.argv[1]) as z:
    names = z.namelist()
    if len(set(names)) != len(names) or required.difference(names):
        sys.exit("Duplicate or missing bundle files")
    for name in names:
        path = Path(name)
        if not name.startswith("dmg7zz.app/") or ".." in path.parts or path.name.startswith(("._", ".DS_Store")):
            sys.exit("Unexpected archive entry")
        data = z.read(name)
        if b"com.apple.quarantine" in z.getinfo(name).extra:
            sys.exit("Unexpected quarantine metadata")
        if name in required and not data:
            sys.exit("Empty bundle file")
        if name in (resources+"7zz", root+"MacOS/dmg7zz") and not (z.getinfo(name).external_attr >> 16 & 0o111):
            sys.exit("Executable bit missing")
        if any(s.encode(enc) in data for s in needles for enc in ("utf8", "utf-16-le", "utf-16-be")):
            sys.exit("Local path or download metadata detected in " + name)
print("App archive checks passed")

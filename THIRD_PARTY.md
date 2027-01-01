# Licensing

CC0 1.0 Universal applies to the rights the project contributors hold and dedicate in dmg7zz's own code, documentation and icon. It does not cover third-party components or trademarks.

## 7-Zip 26.07

Copyright (C) 1999–2026 Igor Pavlov. [Upstream binaries and source](https://github.com/ip7z/7zip/releases/tag/26.07).

dmg7zz invokes 7zz as a separate command-line program. The build combines the upstream macOS arm64 and x86-64 executables using lipo and signs the result ad hoc. No 7-Zip source changes are made.

In dmg7zz.app/Contents/Resources, see 7zip-mac-License.txt and 7zip-mac-x64-License.txt for the upstream notices, including the unRAR restriction and BSD terms. LGPL-2.1.txt contains the GNU Lesser General Public License. The corresponding upstream source is included as 7z2607-src.tar.xz. Extract it with `tar -xf 7z2607-src.tar.xz`. See Native/build.sh for the checksums and packaging steps.

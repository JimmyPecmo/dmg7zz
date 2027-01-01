# dmg7zz

<img src="icon.png" width="80" alt="dmg7zz icon">

Install Mac apps from DMG files without mounting the disk image. The SwiftUI window shows extraction progress and lets you choose where to install apps. The default destination is `~/Applications`.

## Install v2.0

Requires **Apple silicon and macOS 13 or later**. The interface is universal, but the bundled 7-Zip executable is arm64 only.

1. Download [dmg7zz-v2.0.zip](https://github.com/JimmyPecmo/dmg7zz/releases/download/v2.0/dmg7zz-v2.0.zip).
2. Unzip it, then unzip the enclosed `dmg7zz-preview.zip`.
3. Move `dmg7zz.app` to Applications and open it. The published build is ad hoc signed. macOS may prevent it from opening.

Drop a DMG into the window or select one using the file picker. Use disk images from sources you trust. Diagnostic logs are in `~/Library/Logs/dmg7zz` and may contain local paths.

## Build from this checkout

On an Apple silicon Mac with Xcode command line tools and Python 3, run from the repository root:

```sh
bash Native/build.sh "$PWD/dmg7zz-local.zip"
```

The script builds the SwiftUI interface, checks the Zsh engine syntax, signs the app locally and packages a single ZIP. An internet connection is required. For now the script downloads the checksum-pinned v1.3 release for **7zz and its accompanying documentation only**.

The [original v2.0 workflow run](https://github.com/JimmyPecmo/dmg7zz/actions/runs/50674337708) built commit `f3678c3` on `dev/swiftui`. The historical v2.0 tag contains only the README and icon. This checkout includes the engine recovered from that release with its version label corrected. The original Python adapter and its test are retained for reference. The build no longer generates code from an Automator workflow.

When using the preview workflow, extract the Actions artifact first. The ZIP **inside** the artifact is the distributable app archive.

## Third-party software

dmg7zz bundles [7-Zip](https://www.7-zip.org/) 26.06 by Igor Pavlov. See the bundled `Contents/Resources/License.txt` for the LGPL, unRAR restriction and BSD terms. [7-Zip downloads and source](https://www.7-zip.org/download.html).

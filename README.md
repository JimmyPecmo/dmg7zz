# dmg7zz

<img src="icon.png" width="80" alt="dmg7zz icon">

Install Mac apps from DMG files without mounting the disk image. The SwiftUI window shows extraction progress and lets you choose where to install apps. The default destination is `~/Applications`.

## Install v2.0

Requires **Apple silicon and macOS 13 or later**. The interface is universal, but the bundled 7-Zip executable is arm64 only.

1. Download [dmg7zz-v2.0.zip](https://github.com/JimmyPecmo/dmg7zz/releases/download/v2.0/dmg7zz-v2.0.zip).
2. Unzip it, then unzip the enclosed `dmg7zz-preview.zip`.
3. Move `dmg7zz.app` to Applications and open it. The published build is ad hoc signed. macOS may prevent it from opening.

Drop a DMG into the window or select one using the file picker. Use disk images from sources you trust. Diagnostic logs are in `~/Library/Logs/dmg7zz` and may contain local paths.

## Build v2.0.1 from source

On macOS with Xcode command line tools, Python 3 and internet access, run from the repository root:

```sh
bash Native/build.sh "$PWD/dmg7zz-v2.0.1-universal.zip"
```

This builds the SwiftUI interface for Apple silicon and Intel, checks the Zsh engine syntax, verifies pinned downloads from 7-Zip, combines the two helper architectures and signs the app ad hoc. The final ZIP is checked for required files and common local paths. Architecture checks do not replace runtime testing on each platform.

For a GitHub Actions build, unpack the downloaded artifact once. Publish only the inner `dmg7zz-v2.0.1-universal.zip` containing the app.

The [original v2.0 build](https://github.com/JimmyPecmo/dmg7zz/actions/runs/50674337708) used commit `f3678c3`. The historical v2.0 tag contains only the README and icon. The installer engine is now in Native/engine.zsh. The old Automator adapter is no longer part of the build.

## License

[CC0 1.0 Universal](LICENSE) applies to dmg7zz's own material to the extent of the rights dedicated. Bundled [7-Zip](https://www.7-zip.org/) has [separate terms and source](THIRD_PARTY.md).

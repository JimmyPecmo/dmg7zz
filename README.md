# dmg7zz

<img src="icon.png" width="80" alt="dmg7zz icon">

[![Listed on OpenMacApps](https://openmacapps.com/badge-large.svg)](https://openmacapps.com/apps/dmg7zz/)

Install Mac apps from DMG files without mounting the disk image. The SwiftUI window shows extraction progress and lets you choose where to install apps. The default destination is `~/Applications`.

## Install v2.0.1

Requires **macOS 13 Ventura or later** on Apple silicon or Intel.

1. Download [dmg7zz-v2.0.1-universal.zip](https://github.com/JimmyPecmo/dmg7zz/releases/download/v2.0.1/dmg7zz-v2.0.1-universal.zip).
2. Unzip the file once and move `dmg7zz.app` to Applications.
3. Open dmg7zz. The app is ad hoc signed and has not been notarized by Apple, so macOS may prevent it from opening.

[Release notes](https://github.com/JimmyPecmo/dmg7zz/releases/tag/v2.0.1) · [All releases](https://github.com/JimmyPecmo/dmg7zz/releases)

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

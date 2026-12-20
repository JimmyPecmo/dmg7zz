<h1>
  <img src="icon.png" alt="Icon" width="64" height="64" align="absmiddle"> dmg7zz
</h1>

**A lightweight, mountless DMG application installer for macOS, powered by 7-Zip.**

dmg7zz allows you to extract and install macOS applications directly from DMG files without mounting disk images. Built with SwiftUI and Zsh, it includes a standalone 7-Zip executable, eliminating the need for Homebrew or additional software.

## Features

- 📦 Extract applications directly from DMG files.
- 🚫 Completely mountless — no `hdiutil` or mounted volumes.
- 🖱️ Native macOS file selection and drag-and-drop support.
- 📂 Choose an installation folder. dmg7zz remembers your choice and defaults to `~/Applications`.
- 📈 Follow live extraction progress and expand **More Details** for a rate graph and estimated time remaining when available.
- 🔒 Preserves original developer code signatures.
- 🛡️ Performs application integrity and macOS security checks.
- 🔄 Safely replaces existing applications with backup and rollback protection.
- 📝 Maintains persistent diagnostic logs.
- 🧹 Automatically cleans up temporary extraction files.
- ⚡ Includes 7-Zip — no external dependencies.

## Installation

Requires macOS 13 Ventura or later.

1. Download the v2.0 app ZIP from [Releases](https://github.com/JimmyPecmo/dmg7zz/releases).
2. Extract the downloaded ZIP archive.
3. Move `dmg7zz.app` into your Applications folder.
4. Open dmg7zz.

No Homebrew, separate 7-Zip installation, or Terminal configuration is required.

## Usage

### Method 1: Open the application

1. Double-click `dmg7zz.app`.
2. Optionally click **Change Destination…** to choose a writable folder.
3. Click **Select DMG…** and choose one or more DMG files.
4. Follow the progress in the window. **Cancel** stops the current extraction and continues with the next DMG.

### Method 2: Drag and drop

Drag one or more DMG files onto the dmg7zz window or `dmg7zz.app` to use the saved destination.

When the queue finishes, Finder opens the destination folder once if any applications were installed.

## How it works

dmg7zz uses the bundled 7-Zip command-line executable (`7zz`) to extract DMG contents into a temporary workspace.

It then locates valid application bundles, verifies their code signatures, stages them for installation, performs macOS security assessments, and installs them into the selected folder.

Alternate data stream extraction is disabled to prevent certain macOS filesystem metadata artifacts from interfering with application code signatures.

Disk images are never mounted during this process.

## Security

dmg7zz is designed to preserve macOS security mechanisms.

- Original developer signatures are retained and verified.
- Download quarantine information is preserved when present.
- Applications that fail integrity or security checks are rejected.
- Existing applications are backed up during replacement.
- The default destination requires no administrator privileges.

Always download applications from trusted sources. Successful extraction and verification do not guarantee that an application is free of malicious behavior.

## Diagnostic logs

Diagnostic logs are stored in:

`~/Library/Logs/dmg7zz/`

These logs contain extraction results, signature verification details, metadata diagnostics, and installation information.

If you encounter an issue, please open a GitHub issue with the relevant error message and diagnostic logs. Remove any private information before sharing logs publicly.

## Limitations

- Not all DMG filesystem formats are supported by 7-Zip.
- DMGs containing only `.pkg` installers are not supported.
- Applications with invalid signatures or failed security assessments are not installed.
- Applications requiring additional installation procedures may not function correctly.

## Third-party software

dmg7zz bundles the standalone 7-Zip command-line executable (`7zz`).

**7-Zip**, developed by Igor Pavlov, is distributed primarily under the GNU Lesser General Public License (GNU LGPL), with additional license terms applying to certain components.

- Official website: https://www.7-zip.org/
- Source code: https://github.com/ip7z/7zip
- Official releases: https://github.com/ip7z/7zip/releases

The original 7-Zip license notices are included with dmg7zz.

dmg7zz is an independent project and is not affiliated with or endorsed by 7-Zip, Igor Pavlov, or Apple Inc.

## License

The dmg7zz source code and bundled third-party components are subject to their respective licenses. See the accompanying license files for details.

---

Made for macOS. Powered by 7-Zip. Completely mountless.

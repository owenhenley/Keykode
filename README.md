# Keykode

<img src="Resources/AppIcon.png" alt="Keykode icon" width="128" align="right">

Keykode is a macOS app for offloading camera media safely. It copies one card or folder to up to three destinations at once, verifies every file with xxHash64, writes a checksum report, and can seal each copy with an [ASC MHL](https://theasc.com/society/ascmitc/asc-media-hash-list) (v2.0).

**Version 1.0.0** · macOS 27 or later · Apple Silicon

![Keykode copying a card to two destinations: one copy verifying, one completed](docs/screenshot.png)

## Features

- **One source, up to three destinations.** Drop a card or folder on the source tile and drop drives on the destination tiles, or click a tile to browse.
- **Fast, verified copies.** The source is read once in 8 MB chunks and written to every destination at the same time. Files are written under a temporary name and only get their real name after they pass verification, so a half-copied file never looks like a good one.
- **Three verification modes**, from fastest to most thorough:

  | Mode | What's checked |
  |---|---|
  | **Transfer** | Source hashed while copying; destination file sizes checked |
  | **Source** (default) | As Transfer, plus a second, independent read of the source to catch card or reader errors |
  | **Source & Destination** | As Source, plus every destination is read back and its hash compared |

- **ASC MHL v2.0.** Optionally seals each destination folder with an `ascmhl/` generation and `ascmhl_chain.xml`. Existing history on the source is carried forward and verified. Turning this on uses Source & Destination verification.
- **Checksum report.** Each transfer writes a `Keykode_….log` with every file's xxHash64, the verification mode, and anything skipped or failed.
- **Fails early.** An unreadable folder, unreadable file or checksum mismatch stops the transfer straight away with a clear error.
- **Collapse folder structure** (optional). Copies only video files into one flat folder per destination and renames clashing names automatically.
- **Ignored file extensions.** Skip sidecar files such as `.lrf` or `.xml`.
- **Menu bar icon** (optional). Shows overall progress (1–100%) next to the icon while a transfer runs.
- **Menu bar panel.** Clicking the menu bar icon opens a panel with overall and per-destination progress, plus Open Keykode, Settings and Quit actions.
- **Quick Finder access.** Right-click a drive tile or transfer row to reveal its source or copied folder in Finder. Volume, folder and film icons use thin outlines.
- **Time remaining and safe cancellation.** Transfers show an estimated time and offer cancellation only after confirmation; verified files stay in place and partial files are removed.
- Copied folders land in `Destination/<SourceFolderName>/`, with modification dates preserved.

## Installing

1. Download or build `Keykode.app` (see below).
2. Drag it into **Applications**.
3. The current build isn't notarized yet, so the first launch needs approval: right-click the app → **Open**, or go to **System Settings → Privacy & Security → Open Anyway**.

## Building from source

Requires Xcode (Swift 6) on macOS 27 or later. No other dependencies: xxHash is bundled in `Sources/CXXHash`.

```sh
swift build          # debug build
swift test           # run the test suite
./build_app.sh       # release build → dist/Keykode.app and dist/Keykode-<version>.zip
open dist/Keykode.app
```

`build_app.sh` signs the app locally (ad hoc, with hardened runtime). Distributing it publicly requires a Developer ID certificate and Apple notarization.

## Project layout

```
Sources/Keykode/
  Keykode.swift, AppInfo.swift   App entry point; name and version
  Models/                        Copy engine, xxHash, checksum log, ASC MHL, settings
  Models/Transfer/               Preflight checks, source scanning, transfer coordination
  ViewModels/                    UI state
  Views/                         SwiftUI views
  MenuBar/                       Menu bar icon and progress
Sources/CXXHash/                 Vendored xxHash 0.8.3 (BSD 2-Clause)
Tests/KeykodeTests/              Unit, integration, UI and snapshot tests
Resources/                       App icon (regenerate with scripts/make_icon.swift)
```

## Testing

The test suite uses Swift Testing, [ViewInspector](https://github.com/nalexn/ViewInspector) and [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing). Checksums and ASC MHL output are checked against independent references: known xxHash vectors, the official ASC MHL XML schemas, and values produced by the official `ascmhl` tool.

To measure coverage:

```sh
swift test --enable-code-coverage
xcrun llvm-cov report .build/out/Products/Debug/KeykodeTests.xctest/Contents/MacOS/KeykodeTests \
  -instr-profile=.build/out/Products/Debug/codecov/default.profdata \
  -ignore-filename-regex='(\.build|Tests/|CXXHash)'
```

## Credits

- [xxHash](https://github.com/Cyan4973/xxHash) by Yann Collet, BSD 2-Clause licence (`Sources/CXXHash/LICENSE`).
- ASC MHL is a specification of the American Society of Cinematographers' Motion Imaging Technology Council.

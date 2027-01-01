# Keykode

<img src="Resources/AppIcon.png" alt="Keykode icon" width="128" align="right">

Keykode is a macOS app for offloading camera media safely. It copies up to five cards or folders to up to five destinations, verifies every file with xxHash64 and writes a checksum report.

**Version 1.0.0** · macOS 27 or later · Apple Silicon

<p align="center">
  <img src="docs/screenshot.png" alt="Keykode copying a card to two destinations: one copy verifying, one completed" width="820">
</p>

<table align="center">
  <tr>
    <td align="center" valign="top">
      <img src="docs/mounted-drives.png" alt="Keykode showing mounted drives with Source and Destination buttons" height="220"><br>
      <sub>Mounted drives</sub>
    </td>
    <td align="center" valign="top">
      <img src="docs/settings.png" alt="Keykode settings" height="220"><br>
      <sub>Settings</sub>
    </td>
    <td align="center" valign="top">
      <img src="docs/menu-bar-panel.png" alt="The Keykode menu bar panel showing overall and per-destination progress" height="220"><br>
      <sub>Menu bar panel</sub>
    </td>
  </tr>
</table>

## Features

- **Up to five sources and five destinations.** Drop cards or folders on the source tiles and drives on the destination tiles, or click anywhere in the Source or Destination panel to browse. Each source is copied to every selected destination. The add tile stays below the bottom drive until the limit is reached, with no visible counter.
- **Mounted drives in the middle.** While idle, the middle lists mounted volumes not already used as a source or destination, with **Open in Finder** / **Source** / **Destination** buttons and drag-and-drop onto either column. **Open in Finder** or double-clicking a drive opens a folder in Finder, or reveals a file in its containing folder. Right-click a drive to eject it. Selected drives disappear from the list and return when removed; while a transfer runs the middle switches to source → destination progress rows.
- **Fast, verified copies.** The source is read once in 8 MB chunks and written to every destination at the same time. Files are written under a temporary name and only get their real name after they pass verification, so a half-copied file never looks like a good one.
- **Two verification modes**, from fastest to most thorough:

  | Mode | What's checked |
  |---|---|
  | **Source** (default) | Source hashed while copying and again on a second, independent read to catch card or reader errors; destination file sizes checked |
  | **Source & Destination** | As Source, plus every destination is read back and its hash compared |

- **Checksum report.** Each transfer always records a checksum report listing every transferred file as `checksum  bytes  source -> destination`, along with the verification mode and anything skipped or failed. **Write transfer log to destination** (on by default) also saves a `Keykode_….log` beside the copied files; turning it off keeps the report in **Settings → Transfer log history** only, where reports can be reviewed in full or revealed in Finder.
- **Fails early.** An unreadable folder, unreadable file or checksum mismatch stops the transfer straight away with a clear error.
- **Collapse folder structure** (optional). Copies only the video files — nothing else — without subfolders, renaming clashing names automatically. When enabled, choose whether the videos go into a source-named folder or directly into the destination folder. Direct-to-destination is available for a single source; with multiple sources each goes into its own folder, using Finder-style ` 2`, ` 3`, … suffixes when source names match.
- **Ignored file extensions.** Skip sidecar files; defaults are `.lrf`, `.lrv`, `.thm`, `.xml`, `.xmp`.
- **Auto-set source disk** (off by default). When enabled, picks mounted disks as sources when their names match the saved patterns — defaults: `A*_*`, `ARRI UDF`, `B*_*`, `EOS_DIGITAL`, `NIKON *`, `NO NAME`, `OsmoAction`, `SD_Card`, `UNTITLED` (`*` matches any text, `?` matches one character). Patterns are managed as pills like ignored extensions; turning it off disables and grays out the pill list.
- **Menu bar icon** (on by default). A monochrome card icon matching the app icon adapts to light and dark menu bars, and shows overall progress (1–100%) next to it while a transfer runs. Turning it off is remembered.
- **Menu bar panel.** Clicking the menu bar icon opens a rounded panel with overall and per-source → destination progress, plus Open Keykode, Settings and Quit actions.
- **Dock icon progress.** While a transfer runs, the system Dock progress bar fills smoothly beneath the Keykode Dock icon in small increments and disappears when the transfer finishes.
- **Completion notification.** When a transfer finishes or fails, Keykode sends a notification with the file count and drive names (macOS asks for notification permission the first time). Cancelling manually does not send a notification.
- **Translucent interface.** The window, panels and dialogs use a frosted-glass backdrop that follows the system Reduce Transparency accessibility setting, falling back to solid dark surfaces when it is enabled.
- **Settings.** One list with auto-set source disk patterns, eject-on-complete, folder layout, ignored extensions, verification, transfer-log toggle and menu bar icon — all remembered between launches. Progress uses Kodak yellow for transfer and green for verification.
- **Quit safely.** Quitting works from any screen, including while Settings is open. During a transfer Keykode warns first: Cancel keeps copying, while Continue cancels the transfer, cleans up partial files and quits.
- **Quick Finder access.** Right-click a drive tile or transfer row to reveal its source or copied folder in Finder. Drive tiles can also be ejected from the right-click menu, and unmounted drives disappear from the tiles automatically. Volume, folder and film icons use thin outlines.
- **Eject source when done** (optional). Eject the source disk automatically after a successful transfer.
- **Time remaining and safe cancellation.** Transfers show an estimated time and offer cancellation only after confirmation; verified files stay in place and partial files are removed.
- Folder sources land in `Destination/<SourceFolderName>/` (with Finder-style suffixes for duplicate source names), with modification dates preserved.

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

`build_app.sh` signs the app locally with hardened runtime. It uses the trusted code-signing identity `Keykode Local Signing` when one is available in your keychain (or the identity named by `KEYKODE_SIGNING_IDENTITY`), and otherwise falls back to ad-hoc signing. Ad-hoc signatures change on every build, so macOS treats every rebuild as a new app and re-asks for removable-volume access; a stable signing identity avoids that. Distributing it publicly requires a Developer ID certificate and Apple notarization.

Build numbers (`CFBundleVersion`) come from the `BuildNumber` file at the repository root and are incremented automatically after each successful build; they are shown in Settings as “Version x.y.z (Build n)”. Override with `KEYKODE_BUILD_NUMBER=<n>` when you need a specific build number without changing the counter.

## Project layout

```
Sources/Keykode/
  Keykode.swift, AppInfo.swift   App entry point; name and version
  Models/                        Copy engine, xxHash, checksum log, settings
  Models/Transfer/               Preflight checks, source scanning, transfer coordination
  ViewModels/                    UI state
  Views/                         SwiftUI views
  MenuBar/                       Menu bar icon and progress
Sources/CXXHash/                 Vendored xxHash 0.8.3 (BSD 2-Clause)
Tests/KeykodeTests/              Unit, integration, UI and snapshot tests
Resources/                       App icon (regenerate with scripts/make_icon.swift)
```

## Testing

The test suite uses Swift Testing, [ViewInspector](https://github.com/nalexn/ViewInspector) and [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing). Checksums are checked against known xxHash reference vectors generated with `xxhsum`.

`swift test` skips the integration tests so day-to-day runs stay fast. They include full transfers and a 1 GiB file transfer; run them before bumping the version or creating a release tag:

```sh
scripts/test_release.sh
# or: KEYKODE_RUN_INTEGRATION_TESTS=1 swift test
```

The optional >4 GiB transfer test needs about 9 GB of free temp disk; enable it explicitly during release checks with `KEYKODE_RUN_HUGE_FILE_TESTS=1 scripts/test_release.sh`.

To measure coverage:

```sh
swift test --enable-code-coverage
xcrun llvm-cov report .build/out/Products/Debug/KeykodeTests.xctest/Contents/MacOS/KeykodeTests \
  -instr-profile=.build/out/Products/Debug/codecov/default.profdata \
  -ignore-filename-regex='(\.build|Tests/|CXXHash)'
```

## Credits

- [xxHash](https://github.com/Cyan4973/xxHash) by Yann Collet, BSD 2-Clause licence (`Sources/CXXHash/LICENSE`).

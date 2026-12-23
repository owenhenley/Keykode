# Handoff prompt: continue work on Keykode

Copy everything below this line into the new agent.

---

You are taking over development of **Keykode**, a macOS SwiftUI app at `/Users/ohy05/Keykode`. Read `AGENTS.md` in that folder first; it has the build/test commands, conventions and versioning rules, and it is authoritative.

## What Keykode is
A camera-media offload tool (similar in spirit to Hedge OffShoot): copy one source (card/folder) to up to 3 destinations, verify with xxHash64 (XXH64), write a checksum log, and optionally seal each destination with an ASC MHL v2.0 (not legacy MHL).

- Swift Package (Swift 6, macOS 27+), not an Xcode project. Executable target `Keykode`, vendored C target `CXXHash` (xxHash 0.8.3), test target `KeykodeTests`.
- Git repository (`main`, remote `git@github.com:owenhenley/keykode.git`). Don't commit or push unless the user asks.
- Older names (Shift, MagRun, Keycode) are gone everywhere. The name is spelled **Keykode**; bundle ID `com.keykode.app`.

## Current state (version 1.0.0)
- `swift test`: **190 tests in 34 suites, all passing**. Line coverage was ~95% at the last measurement (command in `AGENTS.md`).
- Latest build: `dist/Keykode.app` and `dist/Keykode-1.0.0.zip`. Self-contained (no Homebrew dylibs), ad-hoc signed with hardened runtime, `codesign --verify --strict` passes. Gatekeeper (`spctl`) rejects it, as expected for ad-hoc signing.
- Git: commit `dc2208b` "alpha v1.3" (the user's chosen message; the app version at that commit was 0.1.3) is pushed to `origin/main`. `.gitignore` excludes `.build/`, `.DS_Store` and `dist/`; release builds are not committed.
- The project moved from `/Users/ohy05/Development/Keykode` to `/Users/ohy05/Keykode`. The old folder still holds only a stale `.build/` (including the `ascmhl` venv); ask before deleting it. The `ascmhl` 1.2 venv now exists at `/Users/ohy05/Keykode/.build/ascmhl-venv` (Python 3.13 from Homebrew).

## Architecture map
- `Sources/Keykode/Keykode.swift`: app entry and AppDelegate wiring (menu bar controller, expanded-interface panel actions).
- `AppInfo.swift`: name and version (single source of truth for the version).
- `Models/`: copy engine (`CopyEngine`, `FileDescriptorIO`, 8 MB chunks, one source read feeding all destinations, `.keykode-partial` temp files renamed only after verification), `XXHash`, `ChecksumLog`, `DriveInfo`, `FileClassifier` / `CollapsedNameResolver` (collapse mode), `VerificationMode`, `AppSettings` (with `InMemorySettingsStore` for tests), and the ASC MHL pieces (`ASCMHLGenerator`, `ASCMHLXMLRenderer`, `ASCMHLC4`, `ASCMHLHistory*`).
- `Models/Transfer/`: `TransferPreflight`, `SourceScanner`, `TransferCoordinator`, `OverallTransferProgress` (Foundation `ProgressManager`), `ProgressThrottler`, `ChecksumLogWriter`, the ASC MHL sealer, and models.
- `ViewModels/TransferViewModel.swift`: UI state only.
- `Views/`: `ContentView` (source tile | transfers list | destination tiles), `SettingsView`, `ErrorModal`, `DriveTile`, `DestinationDropZone`, `DriveSelector`, `TransferRow`, `TransferProgressBar`, and `Support/AppColors.swift` (`Color.kodakYellow` = #FBB81B, the brand accent).
- `MenuBar/`: `MenuBarController` (testable, protocol-based), `AppKitMenuBarStatusItem` (expanded-interface API, SF Symbol `sdcard` plus a " NN%" title during transfers), and `MenuBarPanel`/`MenuBarPanelView` for overall and per-destination progress and app actions.
- `scripts/make_icon.swift`: regenerates `Resources/AppIcon.png`/`.icns`. The icon is a graphite CFexpress-style card on dark grey, with a Kodak-yellow (#FBB81B to #EFA70C) top band and triangle and a yellow "KEYKODE" wordmark.
- `build_app.sh`: release build, bundle, ad-hoc sign, copy to `dist/`, zip.

## Behaviour the user has settled (don't change without asking)
- Settings order: Show menu bar icon; Collapse folder structure; Create ASC MHL; Ignored file extensions (pill UI); Verification (last; a grouped box with three radio options). A signature at the bottom reads "Keykode / Version x.y.z".
- Verification modes: Transfer (fastest; source hashed while copying, destination size check), **Source** (default; plus an independent second source read), Source & Destination (plus a hash read-back of every destination). Turning on ASC MHL forces Source & Destination; choosing a weaker mode turns ASC MHL off.
- Folder sources land in `Destination/<SourceFolderName>/…`; the checksum `.log` goes in the destination root. Modification dates are preserved. An existing `ascmhl/` history on the source is carried forward and a new generation is appended.
- Fail early: any unreadable subfolder or file, or any verification mismatch, stops the transfer with an error modal and leaves no partial files.
- Empty tiles say "Drop source or browse" and "Drop destinations or browse".
- Primary buttons (Start Transfer, Error OK, Settings Close), the Settings toggles and the selected Verification option use Kodak yellow with dark text. Progress bars stay blue (transfer) and green (verification).
- **No Codex-specific code.** The user explicitly rejected it.

## Decision history (why things are the way they are)
In roughly chronological order, these are the direction calls the user made. Respect them, and don't reopen them unless the user does.

1. **Origin:** started as an OffShoot-style offloader called "Shift". The user supplied OffShoot screenshots as the design reference and asked for a dark theme, one source plus up to 3 destinations, a dual-state progress bar (blue = transfer, green = verification), fail-early error modals, and Apple Silicon optimisation.
2. **Hashing:** SHA-256 was rejected; **xxHash64** is required. Originally linked from Homebrew, it was later vendored (xxHash 0.8.3) so the app bundle is self-contained.
3. **Layout:** the user prefers OffShoot's **left-to-right** layout: source tile on the left, transfers in the middle, destination tiles on the right. Source and destination tiles look the same. There's no "Add" button, just drop zones you can drag onto or click to browse, labelled "Drop source or browse" / "Drop destinations or browse". Destinations are vertically centred. No visible window title, and the header matches the rest of the window (no harsh black).
4. **Settings:** one single list in a sheet, not a traditional separate preferences window (the user disliked that). Opened with ⌘, and the app menu's Settings item. Settings persist locally (UserDefaults).
5. **Menu bar icon:** optional and **off by default**. Clicking it opens the expanded-interface panel with overall and per-destination progress plus Open Keykode, Settings and Quit actions. During transfers the icon also shows a 1–100% figure.
6. **Collapse folder structure:** off by default, and only an on/off toggle (not a folder picker). It copies video files only into one flat folder per destination. Name clashes are resolved by prefixing the parent folder name. Collapse activity is recorded in the checksum log.
7. **Codex:** the user asked about a native Codex engine, then explicitly said **don't do any Codex work**. None exists; don't add it.
8. **Safety fix:** unreadable subfolders or files must stop the transfer with an error, never be silently skipped (tests cover this).
9. **Verification speed:** the user asked to move towards OffShoot's "Source" style for speed, then to expose all three OffShoot modes (Transfer / Source / Source & Destination) as a setting. **Source is the default.**
10. **ASC MHL:** the user wants **ASC MHL v2.0, not legacy MHL**, modelled on OffShoot's docs (docs.hedge.video, "logging#media-hash-lists" and "verification"). The user chose: each folder source is copied into **its own folder** on the destination; ASC MHL **requires Source & Destination** verification (as OffShoot does); use the **latest `ascmhl` (1.2)** as the reference tool.
11. **Naming:** Shift → MagRun → Keycode → **Keykode** (final spelling). The rename was applied everywhere: code, bundle, folders, settings domain and on-disk leftovers. The user then moved the repo to `/Users/ohy05/keykode` (lowercase).
12. **Code quality:** the user asked for a tidy, SOLID codebase with relevant tests and good coverage. This produced the current split into Transfer/ components and ~95% line coverage. UI tests use ViewInspector plus snapshot tests ("whatever you think is best").
13. **Settings polish:** ignored extensions use a pill UI matching the other rows. Verification is a clearly grouped three-option radio section, placed **last** in the list. An "About" signature at the bottom shows name and version.
14. **Versioning:** the project started at **0.1** and reached **1.0.0** with the user's OK. The user wants to be *prompted* when a bump is warranted.
15. **Visual identity:** the icon is a CFexpress Type A–style card (not an SD card), on a dark grey background. Dark blue was rejected as too saturated in favour of neutral graphite. The top band and triangle are **Kodak yellow (#FBB81B)**, with a yellow "KEYKODE" wordmark. The same yellow is the app's accent for primary buttons, toggles and the selected Verification option.
16. **Distribution:** the user wants a portable `.app` they can drag into Applications, and eventually a **public website download (not the App Store)**. That needs Developer ID plus notarization, which requires the paid Apple Developer Program, which they don't have yet.

## Open items and unverified points
1. Ask the user to confirm on real hardware that (a) Settings toggles render yellow when ON (`.tint` on a macOS switch), and (b) the menu bar shows the percentage during a transfer. Both are covered by tests but have not been seen live.
2. The only blue left in Settings is the "+" on the "Add…" extension pill. Ask whether it should be yellow.
3. A folder on the internal disk shows the whole disk's used space as its "size" on the tiles. This was offered as a fix earlier and never answered.
4. **Public release:** the user wants Developer ID signing plus notarization for website download (not the App Store). They currently have only *Apple Development* certificates. Paid Apple Developer Program membership (US$99/yr) is required. Once they have a "Developer ID Application" certificate and have run `xcrun notarytool store-credentials keykode-notary ...`, extend `build_app.sh` to: sign with `--options runtime --timestamp --sign "Developer ID Application: …"`, submit with `notarytool submit --wait`, run `stapler staple`, re-zip, and check that `spctl --assess` says "Notarized Developer ID". Fall back to ad-hoc signing when no identity is configured. Never put credentials in the repo. Optionally offer a signed and notarized `.dmg`.

## How to work with this user
- Short, plain-English summaries; they test by opening the built app. After a build they often want Finder opened on it: `open -R dist/Keykode.app`. Quit the running copy first: `pkill -f "Keykode.app/Contents/MacOS/Keykode"`.
- Their messages often contain typos; infer intent and ask only when genuinely ambiguous.
- Follow the versioning rule in `AGENTS.md`: after each batch of changes, say whether a major, minor or patch bump is warranted and ask before bumping. For an approved bump, change only `AppInfo.version`; Settings and menu-bar panel snapshots inject the fixed fake version `0.0.0-test`, SettingsViewTests and the production MHL integration check read `AppInfo.version`, and the ASC MHL reference golden uses the fixed fake version. Then rebuild with `./build_app.sh` and delete the previous version's zip from `dist/`.
- Tests must pass legitimately (independent oracles, no weakened assertions); only re-record snapshots for intentional UI changes, and inspect them. Tests must never touch the real UserDefaults.
- When adding dependencies, use versions published at least 7 days ago and pin them.

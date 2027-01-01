# Keykode

macOS SwiftUI app (Swift Package, Swift 6, macOS 27 target) for offloading camera media to up to 3 destinations with XXH64 verification and checksum logs.

## Build, test, run
- Build: `swift build`
- Tests: `swift test` (Swift Testing + ViewInspector + swift-snapshot-testing; must stay green). Integration tests (including the 1 GiB + 123 byte transfer) are skipped by default; run them for version bumps/tags with `scripts/test_release.sh` or `KEYKODE_RUN_INTEGRATION_TESTS=1 swift test`. The optional >4 GiB test needs ~9 GB free temp disk and runs with `KEYKODE_RUN_HUGE_FILE_TESTS=1 scripts/test_release.sh`.
- Coverage: `swift test --enable-code-coverage` then
  `xcrun llvm-cov report .build/out/Products/Debug/KeykodeTests.xctest/Contents/MacOS/KeykodeTests -instr-profile=.build/out/Products/Debug/codecov/default.profdata -ignore-filename-regex='(\.build|Tests/|CXXHash)'`
- App bundle: `./build_app.sh` builds `.build/release/Keykode.app`, signs it with hardened runtime (the trusted `Keykode Local Signing` identity if present, otherwise ad-hoc; override with `KEYKODE_SIGNING_IDENTITY=...`), and copies it to `dist/Keykode.app` plus `dist/Keykode-<version>.zip` (override with `DIST_DIR=...`). Delete the previous version's zip from `dist/` after a bump. After creating a new `dist/` build, always reinstall on this Mac: quit the running Keykode, replace `/Applications/Keykode.app` with `ditto dist/Keykode.app /Applications/Keykode.app`, verify the signature, and relaunch it.
- xxHash 0.8.3 is vendored as the local C target `Sources/CXXHash` (no Homebrew dependency); the bundle must stay self-contained (`otool -L` shows only system libraries).

## Conventions
- Tests must pass legitimately: no weakened assertions, independent oracles (such as known xxHash vectors generated with xxhsum).
- Snapshot images are a UI regression guard: only re-record when the UI intentionally changed, and inspect the new PNGs.
- Tests must never touch the user's real UserDefaults (use `InMemorySettingsStore`).

## Versioning
- Current version: **1.0.0**. Single source of truth: `Sources/Keykode/AppInfo.swift` (`AppInfo.version`); `build_app.sh` writes it into `CFBundleShortVersionString`. A bump only requires changing `AppInfo.version` (tests and snapshots use the fixed fake version `0.0.0-test`, and the real-version checks read `AppInfo.version`). Then rebuild with `./build_app.sh` and delete the previous version's zip from `dist/`.
- Build numbers: `CFBundleVersion` comes from the tracked `BuildNumber` file; `build_app.sh` uses its value and increments it after each successful build. Override with `KEYKODE_BUILD_NUMBER` (one to three dot-separated integers) without changing the counter. `AppInfo.build` reads the bundle's build number for display in Settings. Commit the updated `BuildNumber` file with release changes.
- Scheme (semver): bump the major (1.x → 2.0.0) for breaking changes to on-disk output (checksum log format, destination folder layout) or removed features; the minor (1.0 → 1.1.0) for new features or changes to transfer/verification behaviour; the patch (1.0.0 → 1.0.1) for bug fixes and UI-only tweaks.
- **Agents: after completing a batch of changes, tell the user whether a version bump is warranted (minor or patch, and why) and ask before bumping. Never bump without the user's OK.**
- New-version checklist (run when the user approves a version bump):
  1. Bump `AppInfo.version` (and remove the previous version's zip from `dist/` after rebuilding).
  2. Update `README.md` to match the release.
  3. Update the documentation screenshots in `docs/` (`screenshot.png`, `mounted-drives.png`, `settings.png`, `menu-bar-panel.png`) to reflect the current UI.
  4. Run full regression tests, including `scripts/test_release.sh` (integration tests) and the snapshot suite.
  5. Do a deep bug audit of the changes/release.
  6. Report any bugs found to the user **before** fixing them.

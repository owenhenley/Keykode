# Keykode

macOS SwiftUI app (Swift Package, Swift 6, macOS 27 target) for offloading camera media to up to 3 destinations with XXH64 verification, checksum logs and ASC MHL v2.0.

## Build, test, run
- Build: `swift build`
- Tests: `swift test` (Swift Testing + ViewInspector + swift-snapshot-testing; must stay green)
- Coverage: `swift test --enable-code-coverage` then
  `xcrun llvm-cov report .build/out/Products/Debug/KeykodeTests.xctest/Contents/MacOS/KeykodeTests -instr-profile=.build/out/Products/Debug/codecov/default.profdata -ignore-filename-regex='(\.build|Tests/|CXXHash)'`
- App bundle: `./build_app.sh` builds `.build/release/Keykode.app`, ad-hoc signs it (hardened runtime), and copies it to `dist/Keykode.app` plus `dist/Keykode-<version>.zip` (override with `DIST_DIR=...`). Delete the previous version's zip from `dist/` after a bump.
- xxHash 0.8.3 is vendored as the local C target `Sources/CXXHash` (no Homebrew dependency); the bundle must stay self-contained (`otool -L` shows only system libraries).
- ASC MHL reference tool (ascmhl 1.2, Python 3.13 venv): `.build/ascmhl-venv/bin/ascmhl`; reference repo snapshot in `.build/ascmhl-ref/`.

## Conventions
- Tests must pass legitimately: no weakened assertions, independent oracles (xxhsum, official ascmhl tool, official XSDs).
- Snapshot images are a UI regression guard: only re-record when the UI intentionally changed, and inspect the new PNGs.
- Tests must never touch the user's real UserDefaults (use `InMemorySettingsStore`).

## Versioning
- Current version: **1.0.0**. Single source of truth: `Sources/Keykode/AppInfo.swift` (`AppInfo.version`); `build_app.sh` writes it into `CFBundleShortVersionString`. A bump only requires changing `AppInfo.version` (tests and snapshots use the fixed fake version `0.0.0-test`, and the real-version checks read `AppInfo.version`). Then rebuild with `./build_app.sh` and delete the previous version's zip from `dist/`.
- Scheme (semver): bump the major (1.x → 2.0.0) for breaking changes to on-disk output (checksum log format, ASC MHL layout, destination folder layout) or removed features; the minor (1.0 → 1.1.0) for new features or changes to transfer/verification behaviour; the patch (1.0.0 → 1.0.1) for bug fixes and UI-only tweaks.
- **Agents: after completing a batch of changes, tell the user whether a version bump is warranted (minor or patch, and why) and ask before bumping. Never bump without the user's OK.**

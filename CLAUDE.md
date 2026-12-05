<p align="center">
  <img src="assets/banner-claude.svg" alt="Working notes: how Claude works in storage-manager." width="100%">
</p>

## Toolchain

- Swift 6.4 app `StorageManager` (SwiftUI, SwiftPM, no Xcode project), macOS 27; Xcode 27 as the
  toolchain. The main actor is the default isolation; the scan says `nonisolated`.
- Uses file-tree-kit (walk, duplicates) and swiftui-sunburst (rings); swift-app-bundler builds
  the app (`swift-app-bundler.toml`).
- swift format (`.swift-format`) and SwiftLint (`.swiftlint.yml`), lines at most 100 characters.
- check-pipeline runs every check (`check-pipeline.toml`); markdown-graphics draws the README's
  banner and pictures from `docs/pictures/*.json`.

## Commands

- Tests: `swift test`
- All checks, as CI runs them: `check-pipeline`
- Your own build: `BUILD_FOLDER=<scratchpad>/build SIGN_IDENTITY=- swift-app-bundler build`
- Pictures: `markdown-graphics pictures`

## Hard rules

- Never delete, move or change a file on the user's disk, not even in tests; tests work in a
  temporary folder of their own.
- Never print file or folder names from the user's disk in chat or logs: only counts and sizes.
- Check the look in demo mode only (`-demo YES`, nothing is read), in your own scratchpad build.
- No keychain access and no signing with the user's identity; never run
  `swift-app-bundler identity`. Never quit or replace the user's running app: launch and quit
  only your own copy, by its scratchpad path.
- Duplicates never offer copies that apps or builds own (`Scan.isOwnedByAppOrBuild`).
- The app moves files only through `Cleanup.moveToTrash` (allowed folders, checked again, Trash, never
  delete); emptying the Trash and removing simulators always ask first. Test clean-up only in a
  temporary folder or in demo mode, never on the user's real Trash.
- Visible text only through `Resources/<language>.lproj/Localizable.strings`, English and German
  with the same keys. Never go online.

## Where things go

- App, pages in the sidebar, file rows: `Sources/StorageManager/App.swift`
- The four pages: `Sources/StorageManager/Pages.swift`
- Scan, folder tree, duplicate filter, stored last scan: `Sources/StorageManager/Scan.swift`
- What Clean Up offers and the only code that moves files (to the Trash):
  `Sources/StorageManager/Cleanup.swift`; its page: `CleanupPage.swift`; search: `SearchPage.swift`
- What the pages show and the clean-up actions: `Sources/StorageManager/Model.swift`; demo data:
  `Demo.swift`
- Tests: `Tests/StorageManagerTests/`

## Before every commit

Run `check-pipeline`; add a line to `CHANGELOG.md` for anything a user notices.

## Git

- English everywhere; commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:` …).
- Work on a branch and merge into `main` through a pull request with green CI.
- A release is a tag `vX.Y.Z` that matches `CHANGELOG.md` and `Info.plist`; its CI job
  publishes `Storage-Manager.dmg` as a GitHub release, and Robertwlt03/homebrew-tap moves its
  cask to it within a day (or at once with that repo's workflow run by hand).

<p align="center">
  <img src="assets/banner-claude-footer.svg" alt="storage-manager, built with Claude Code" width="480">
</p>

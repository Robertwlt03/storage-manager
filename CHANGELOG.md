<p align="center">
  <img src="assets/banner-changelog.svg" alt="Changelog: every release of storage-manager, newest first." width="100%">
</p>

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [0.2.0] - 2026-12-05

### Added

- Install, update and remove the app with Homebrew: `brew install --cask
  robertwlt03/tap/storage-manager`. Each tag publishes the disk image as a GitHub release.
- Clean Up offers Xcode's device support files and the logs of apps, both unticked, and counts
  the caches of Yarn, CocoaPods, Composer, Swift packages and Gradle as package caches.

### Changed

- After moving items to the Trash or putting them back, only the free space is measured again
  and moved files leave Large Files and Duplicates; the folders are walked again only once
  emptying the Trash or removing simulators freed space.
- Search shows its results once typing pauses instead of after every key.
- The walk tells hard links apart without a string per file.

## [0.1.0] - 2026-12-01

### Added

- Rebuilt from scratch on file-tree-kit and swiftui-sunburst, with four pages: Overview,
  Folders (as rings), Large Files and Duplicates; in English and German.
- Duplicates leave out files under `~/Library` and `/Library` and inside build folders
  (`build`, `.build`, `dist`, `node_modules`, `vendor`, `DerivedData`), which apps and builds own.
- Looks like System Settings and Finder: a disk bar with a legend, colored tiles that match the
  rings, and Large Files as a table; a double click shows a file in Finder.
- Search for folders and files in the toolbar; the sidebar shows when the scan ran and measures
  again on request; a warning when less than a tenth of the disk is free.
- Large Files: a minimum size, sortable columns, each file's share, and the count and total.
- Folders carry the names Finder shows, in your language.
- Clean Up: app caches, Xcode build files, package caches and installers in Downloads, ticked and moved to the
  Trash in one click, with Put Back; emptying the Trash and removing unavailable simulators ask first.
- The last scan shows at once on the next start while a new one runs.
- Demo mode (`-demo YES`) with made-up data, and `-pane` to open a page.

- The app icon of the earlier Storage Manager: a ring of three pieces, in the blue all project
  icons share.

[0.2.0]: https://github.com/Robertwlt03/storage-manager/releases/tag/v0.2.0
[0.1.0]: https://github.com/Robertwlt03/storage-manager/releases/tag/v0.1.0

<p align="center">
  <img src="assets/banner-footer.svg" alt="storage-manager, free and open source by Robert Walter" width="480">
</p>

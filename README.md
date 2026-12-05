<p align="center">
  <img src="assets/banner-readme.svg" alt="Storage Manager: see at a glance where your storage goes." width="100%">
</p>

A native macOS app that shows where the space in your home folder goes: how full the disk is, which folders are
biggest, which files are large, and which files exist more than once. Clean Up moves caches and build files that apps
make again to the Trash, only after your click, and can put them back; nothing else is ever changed.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/preview-dark.png">
    <img src="assets/preview-light.png" alt="The Folders page in demo mode: a home folder as rings, Movies, Library, Documents, Downloads, Music and Desktop as the first ring, their subfolders fainter outside, and the same folders listed with their sizes." width="720">
  </picture>
</p>

## <img src="assets/icons/features.svg" height="33" align="absmiddle" alt="">What it does

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/pictures/features-dark.svg">
  <img src="assets/pictures/features-light.svg" alt="Overview: how full the disk is, the biggest folders, and what removing copies would free. Folders: your home folder as rings; click a ring or a row to go deeper. Large files: every file of 10 MB or more, biggest first, one click from Finder. Duplicates: files with the same content, without the copies apps and builds own." width="100%">
</picture>

The app speaks English and German and follows the language of your Mac.

## <img src="assets/icons/install.svg" height="33" align="absmiddle" alt="">Install

macOS 27 and [Homebrew](https://brew.sh):

```bash
brew install --cask robertwlt03/tap/storage-manager
```

`brew upgrade --cask storage-manager` updates the app, `brew uninstall --cask storage-manager`
removes it, and `--zap` also removes the stored last scan.

The app is signed ad hoc, not notarized by Apple, so macOS blocks its first start after each
install or update once: click Open Anyway in System Settings › Privacy & Security.

## <img src="assets/icons/use.svg" height="33" align="absmiddle" alt="">Use

Open the app; it measures your home folder right away. For every folder to count, give it Full Disk Access in System
Settings › Privacy & Security; without it, macOS asks once per protected folder. Right-click a file to show it in
Finder.

Two launch arguments help with screenshots and testing:

```bash
open -a "Storage Manager" --args -demo YES -pane folders
```

`-demo YES` shows made-up data and reads nothing from the disk; `-pane` opens `overview`, `folders`, `largeFiles` or
`duplicates`; `-search` starts with a search text.

## <img src="assets/icons/how.svg" height="33" align="absmiddle" alt="">How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/pictures/flow-dark.svg">
  <img src="assets/pictures/flow-light.svg" alt="1 One walk: fts walks the home folder once; folders get their size on disk, like du. 2 Big files: files of 10 MB or more are kept; smaller ones only count in their folder. 3 Leave out: copies in a Library or a build folder never become duplicates. 4 Compare: same size, first megabyte, full read, so very few files are read whole." width="100%">
</picture>

- The walk and the duplicate search come from [file-tree-kit](https://github.com/Robertwlt03/file-tree-kit), the rings
  from [swiftui-sunburst](https://github.com/Robertwlt03/swiftui-sunburst).
- Duplicates never include files under `~/Library` or `/Library`, or inside a folder named `build`, `.build`, `dist`,
  `node_modules`, `vendor` or `DerivedData`: apps and builds own those copies, and removing one loses data or comes
  back with the next build.
- The app never goes online.

## <img src="assets/icons/contribute.svg" height="33" align="absmiddle" alt="">Contribute

Issues and pull requests are welcome. To build the app yourself, with Xcode 27 as the
toolchain, install [swift-app-bundler](https://github.com/Robertwlt03/swift-app-bundler) and
build in this folder; the app lands in `~/Applications`:

```bash
pip install git+https://github.com/Robertwlt03/swift-app-bundler@v0.1.0
```

```bash
swift-app-bundler build --install
```

Without a signing identity of your own the build is signed ad hoc, and macOS asks again for
access to protected folders after each build; `swift-app-bundler identity` creates one once.

The tests build small trees in a temporary folder and never touch your files:

```bash
swift test
```

[check-pipeline](https://github.com/Robertwlt03/check-pipeline) runs every check as CI does:

```bash
check-pipeline
```

## <img src="assets/icons/license.svg" height="33" align="absmiddle" alt="">License

[AGPL-3.0-or-later](LICENSE), Copyright (C) 2026 Robert Walter. Whoever shares a changed
version, or runs one as a service for others, publishes its source code under the same license.

<p align="center">
  <img src="assets/banner-footer.svg" alt="storage-manager, free and open source by Robert Walter" width="480">
</p>

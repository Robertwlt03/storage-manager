import AppKit
import FileTreeKit
import Foundation
import Observation

/// What the pages show: the scan of the home folder, then the duplicates found in it.
@Observable final class Model {
    let isDemo: Bool
    let cleaner: Cleaner
    private(set) var scan: Scan?
    /// Nil while the search for the shown scan still runs.
    private(set) var duplicates: [[FileInfo]]?
    /// When the shown scan finished; at the start the one stored from last time.
    private(set) var scannedAt: Date?
    /// True from the walk until the duplicates of it are found.
    private(set) var isScanning = false

    /// Demo mode (`-demo YES`) shows made-up data and never reads the disk. Otherwise the last
    /// scan shows at once and a new one starts, whether a window is open or not.
    init(demo: Bool) {
        isDemo = demo
        cleaner = Cleaner(demo: demo)
        guard demo else {
            Task { await showLastScan() }
            rescan()
            return
        }
        scan = Demo.scan
        duplicates = Demo.duplicates
        scannedAt = .now
    }

    /// Measures the home folder and what can be cleaned up again; does nothing in demo mode or
    /// while a scan runs.
    func rescan() {
        guard !isDemo, startHomeScan() else { return }
        Task { await cleaner.scan() }
    }

    /// After a clean-up, which measures its own page again: free space at once, and the folders
    /// again only when space was freed. Moving items to the Trash or back leaves the folder sizes
    /// as they were until the next walk; files it moved leave Large Files and Duplicates now.
    func cleanedUp(freedSpace: Bool) {
        guard !isDemo else { return }
        if freedSpace { startHomeScan() }
        let home = NSHomeDirectory()
        let moved = cleaner.moved.map(\.original.path)
        let movedFolders = moved.map { item in item + "/" }
        // lean: every big file against every moved item, once per click; a set of folders would
        // be faster if clean-ups ever move many thousands of items.
        let isMoved = { (file: FileInfo) in
            moved.contains(file.path) || movedFolders.contains(where: file.path.hasPrefix)
        }
        Task {
            let volume = await Task.detached { Volume(path: home) }.value
            // Read after the wait: a scan may have finished meanwhile.
            if let shown = scan {
                let files = shown.files.filter { file in !isMoved(file) }
                scan = Scan(root: shown.root, files: files, volume: volume)
            }
            duplicates = duplicates?.map { group in group.filter { file in !isMoved(file) } }
                .filter { group in group.count > 1 }
        }
    }

    /// Starts a walk of the home folder; false while one runs.
    @discardableResult private func startHomeScan() -> Bool {
        guard !isScanning else { return false }
        isScanning = true
        Task { await scanHome() }
        return true
    }

    private func showLastScan() async {
        let home = NSHomeDirectory()
        let stored =
            await Task.detached(priority: .userInitiated) {
                Snapshot.load().map { snapshot in (snapshot, Volume(path: home)) }
            }
            .value
        guard let (snapshot, volume) = stored, scan == nil else { return }
        scan = snapshot.scan(volume: volume)
        duplicates = snapshot.duplicateGroups
        scannedAt = snapshot.date
    }

    private func scanHome() async {
        let home = NSHomeDirectory()
        let found = await Task.detached(priority: .utility) { Scan.walk(home) }.value
        let finished = Date.now
        scan = found
        scannedAt = finished
        duplicates = nil
        let groups = await Scan.duplicates(among: found.files)
        duplicates = groups
        let snapshot = Snapshot(scan: found, duplicates: groups, date: finished)
        await Task.detached(priority: .utility) { snapshot.save() }.value
        // Only now: a second scan must not start while this search can still overwrite it.
        isScanning = false
    }
}

/// What the Clean Up page shows and does; in demo mode it only pretends and never touches the
/// disk.
@Observable final class Cleaner {
    private let isDemo: Bool
    private(set) var cleanups: [Cleanable]?
    private(set) var simulators: UnavailableSimulators?
    /// Nil when macOS keeps the app out of the Trash.
    private(set) var trashBytes: Int64?
    /// What the last click moved, so it can be put back; empty once the Trash is emptied.
    private(set) var moved: [MovedItem] = []
    private(set) var movedBytes: Int64 = 0
    private(set) var isWorking = false

    init(demo: Bool) {
        isDemo = demo
        guard demo else { return }
        cleanups = Demo.cleanups
        simulators = Demo.simulators
        trashBytes = Demo.trashBytes
    }

    func scan() async {
        guard !isDemo else { return }
        let home = NSHomeDirectory()
        // Apps name their cache folder after their bundle ID, their name or their program.
        let running = Set(
            NSWorkspace.shared.runningApplications.flatMap { app in
                [app.bundleIdentifier, app.localizedName, app.executableURL?.lastPathComponent]
                    .compactMap(\.self)
            })
        let found =
            await Task.detached(priority: .utility) {
                (
                    Cleanup.scan(home: home, running: running),
                    SystemCleanup.unavailableSimulators(home: home),
                    SystemCleanup.trashBytes(home: home)
                )
            }
            .value
        (cleanups, simulators, trashBytes) = found
    }

    func moveToTrash(_ kinds: Set<CleanupKind>) async {
        let chosen = (cleanups ?? []).filter { cleanable in kinds.contains(cleanable.kind) }
        movedBytes = chosen.map(\.bytes).reduce(0, +)
        guard !isDemo else {
            cleanups = cleanups?.filter { cleanable in !kinds.contains(cleanable.kind) }
            trashBytes = (trashBytes ?? 0) + movedBytes
            return
        }
        let home = NSHomeDirectory()
        isWorking = true
        moved = await Task.detached { Cleanup.moveToTrash(chosen, home: home) }.value
        isWorking = false
        await scan()
    }

    func putBack() async {
        let items = moved
        moved = []
        movedBytes = 0
        guard !isDemo else {
            cleanups = Demo.cleanups
            trashBytes = Demo.trashBytes
            return
        }
        await work { Cleanup.putBack(items) }
    }

    func emptyTrash() async {
        if isDemo {
            trashBytes = 0
        } else {
            await work { SystemCleanup.emptyTrash() }
        }
        // Put Back stays while the items may still be there, say when Finder was not allowed.
        if trashBytes == 0 {
            moved = []
            movedBytes = 0
        }
    }

    func deleteSimulators() async {
        guard !isDemo else {
            simulators = nil
            return
        }
        await work { SystemCleanup.deleteUnavailableSimulators() }
    }

    /// Runs a change on disk off the main thread, then measures again.
    private func work(_ job: @escaping @Sendable () -> Void) async {
        isWorking = true
        await Task.detached(operation: job).value
        isWorking = false
        await scan()
    }
}

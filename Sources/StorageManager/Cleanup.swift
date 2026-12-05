import FileTreeKit
import Foundation

/// A kind of thing the Clean Up page offers: what apps and tools make again on their own, plus
/// what waits for the user's tick.
nonisolated enum CleanupKind: String, CaseIterable, Sendable {
    case appCaches, xcodeBuilds, deviceSupport, packageCaches, logs, installers

    /// Device support takes minutes to copy again, logs may hold the trace of a problem, and
    /// installers may be kept on purpose; everything else is made again when needed.
    var isPreselected: Bool { ![.deviceSupport, .logs, .installers].contains(self) }

    /// The only folders this kind takes items from, relative to the home folder.
    var folders: [String] {
        switch self {
        case .appCaches: ["Library/Caches"]
        case .xcodeBuilds: ["Library/Developer/Xcode/DerivedData"]
        case .deviceSupport:
            ["iOS", "watchOS", "tvOS", "visionOS"]
                .map { system in
                    "Library/Developer/Xcode/\(system) DeviceSupport"
                }
        case .packageCaches:
            Cleanup.packageCacheNames.map { name in "Library/Caches/" + name }
                + [".npm/_cacache", ".gradle/caches"]
        case .logs: ["Library/Logs"]
        case .installers: ["Downloads"]
        }
    }
}

/// What one kind found: the items directly in its folders, each moved to the Trash as a whole.
nonisolated struct Cleanable: Identifiable, Sendable {
    let kind: CleanupKind
    let items: [URL]
    let bytes: Int64
    var id: CleanupKind { kind }
}

/// Simulators whose runtime is gone; only Xcode can remove them, and not into the Trash.
nonisolated struct UnavailableSimulators: Sendable {
    let count: Int
    let bytes: Int64
}

/// An item the Clean Up page moved, and where it went, so it can be put back.
nonisolated struct MovedItem: Sendable {
    let original: URL
    let trashed: URL
}

/// Finds what can go and moves it to the Trash. `moveToTrash` is the only way anything leaves
/// its place, and it never deletes.
nonisolated enum Cleanup {
    /// Package managers' folders in `Library/Caches`, counted by the package kind instead.
    /// Not pnpm: its store shares its files with every project as hard links, so moving it
    /// frees almost nothing.
    static let packageCacheNames: Set<String> = [
        "Homebrew", "pip", "Yarn", "CocoaPods", "composer", "org.swift.swiftpm",
    ]
    private static let installerExtensions: Set<String> = ["dmg", "pkg"]

    /// Measures every kind below `home`; caches named like an app in `running` stay.
    static func scan(home: String, running: Set<String>) -> [Cleanable] {
        CleanupKind.allCases.compactMap { kind in
            let items = kind.folders.flatMap { folder in
                candidates(in: home + "/" + folder, kind: kind, running: running)
            }
            let bytes = items.map { item in FileTreeWalker.allocatedBytes(of: item.path) }
                .reduce(0, +)
            return bytes > 0 ? Cleanable(kind: kind, items: items, bytes: bytes) : nil
        }
    }

    /// Moves the items to the Trash, each checked again right before: it must still lie directly
    /// in one of its kind's folders and be no link. What fails stays where it is.
    static func moveToTrash(_ cleanups: [Cleanable], home: String) -> [MovedItem] {
        cleanups.flatMap { cleanable in
            cleanable.items.compactMap { item -> MovedItem? in
                guard isAllowed(item, kind: cleanable.kind, home: home) else { return nil }
                var trashed: NSURL?
                try? FileManager.default.trashItem(at: item, resultingItemURL: &trashed)
                return (trashed as URL?)
                    .map { trashed in MovedItem(original: item, trashed: trashed) }
            }
        }
    }

    /// Moves items back from the Trash where nothing has taken their place.
    static func putBack(_ moved: [MovedItem]) {
        for item in moved where !FileManager.default.fileExists(atPath: item.original.path) {
            try? FileManager.default.moveItem(at: item.trashed, to: item.original)
        }
    }

    static func isAllowed(_ item: URL, kind: CleanupKind, home: String) -> Bool {
        let folder = item.deletingLastPathComponent().resolvingSymlinksInPath().path
        let allowed = kind.folders.map { folder in
            URL(filePath: home + "/" + folder).resolvingSymlinksInPath().path
        }
        // Missing items have no values, so they are not allowed either.
        let values = try? item.resourceValues(forKeys: [.isSymbolicLinkKey])
        return allowed.contains(folder) && values?.isSymbolicLink == false
    }

    private static func candidates(in folder: String, kind: CleanupKind, running: Set<String>)
        -> [URL]
    {
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isUbiquitousItemKey]
        let items =
            (try? FileManager.default.contentsOfDirectory(
                at: URL(filePath: folder), includingPropertiesForKeys: keys,
                options: .skipsHiddenFiles)) ?? []
        return items.filter { item in isCandidate(item, kind: kind, running: running) }
    }

    /// Links and iCloud items stay: moving a link frees nothing, and an iCloud item may be the
    /// only copy.
    private static func isCandidate(_ item: URL, kind: CleanupKind, running: Set<String>) -> Bool {
        let values = try? item.resourceValues(forKeys: [.isSymbolicLinkKey, .isUbiquitousItemKey])
        guard values?.isSymbolicLink == false, values?.isUbiquitousItem != true else {
            return false
        }
        let name = item.lastPathComponent
        switch kind {
        // macOS's own services use their caches all the time.
        case .appCaches:
            // APFS ignores case, so "yarn" is the package kind's "Yarn" folder too.
            return !name.hasPrefix("com.apple.") && !running.contains(name)
                && !packageCacheNames.contains { cache in
                    cache.caseInsensitiveCompare(name) == .orderedSame
                }
        case .installers:
            return installerExtensions.contains(item.pathExtension.lowercased())
        case .xcodeBuilds, .deviceSupport, .packageCaches, .logs:
            return true
        }
    }
}

/// The two clean-ups that cannot go through the Trash, each run by the tool that owns it.
nonisolated enum SystemCleanup {
    /// Nil without Xcode's tools, so `xcrun` never offers to install them.
    static func unavailableSimulators(home: String) -> UnavailableSimulators? {
        let devices = home + "/Library/Developer/CoreSimulator/Devices"
        guard FileManager.default.fileExists(atPath: devices),
            run("/usr/bin/xcode-select", ["-p"]) != nil,
            let output = run("/usr/bin/xcrun", ["simctl", "list", "-j", "devices", "unavailable"]),
            let list = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
            let runtimes = list["devices"] as? [String: [[String: Any]]]
        else { return nil }
        // Each simulator lives in a folder named after its identifier.
        let ids = runtimes.values.joined().compactMap { device in device["udid"] as? String }
        guard !ids.isEmpty else { return nil }
        let bytes = ids.map { id in FileTreeWalker.allocatedBytes(of: devices + "/" + id) }
            .reduce(0, +)
        return UnavailableSimulators(count: ids.count, bytes: bytes)
    }

    static func deleteUnavailableSimulators() {
        _ = run("/usr/bin/xcrun", ["simctl", "delete", "unavailable"])
    }

    /// Finder empties the Trash of every volume; macOS asks once whether the app may tell it to.
    static func emptyTrash() {
        _ = run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"])
    }

    /// What the Trash in the home folder takes; nil when macOS keeps the app out of it.
    static func trashBytes(home: String) -> Int64? {
        let trash = home + "/.Trash"
        guard (try? FileManager.default.contentsOfDirectory(atPath: trash)) != nil else {
            return nil
        }
        return FileTreeWalker.allocatedBytes(of: trash)
    }

    /// Runs a tool of macOS and returns what it printed, or nil when it failed.
    private static func run(_ tool: String, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}

import FileTreeKit
import Foundation

/// A folder with what it takes on disk, like `du`, and its bigger subfolders, biggest first.
nonisolated struct Folder: Identifiable, Hashable, Sendable, Codable {
    let path: String
    /// As Finder shows it, in the user's language for folders such as `Movies`.
    var name: String
    var bytes: Int64
    var children: [Folder]

    var id: String { path }

    init(path: String, bytes: Int64 = 0, children: [Folder] = []) {
        self.path = path
        name = (path as NSString).lastPathComponent
        self.bytes = bytes
        self.children = children
    }

    /// This folder and every folder below it in the tree.
    var withDescendants: [Folder] { [self] + children.flatMap(\.withDescendants) }

    /// The folder at a path below this one; the deepest one still in the tree when the path
    /// leads to a folder too small to be listed.
    func folder(at path: String) -> Folder {
        var current = self
        while current.path != path,
            let next = current.children.first(where: { child in
                path == child.path || path.hasPrefix(child.path + "/")
            })
        {
            current = next
        }
        return current
    }
}

/// What one walk over a folder found: its tree and every file big enough to matter.
nonisolated struct Scan: Sendable {
    /// Smaller folders count in their parent's size but get no ring or row of their own, so a
    /// tree of a million folders stays small in memory.
    static let smallestFolderBytes: Int64 = 1_000_000
    /// Smaller files are neither large nor worth a duplicate search.
    static let smallestFileBytes = DuplicateFinder.defaultSmallestBytes

    let root: Folder
    /// Files of at least `smallestFileBytes`, biggest first; sizes as the file reports them.
    let files: [FileInfo]
    let volume: Volume

    /// Walks `path` in one pass, on the caller's thread; call it from a background task.
    static func walk(_ path: String) -> Scan {
        var builder = TreeBuilder(root: path)
        FileTreeWalker.walk(path) { entry in
            builder.add(entry)
            return !Task.isCancelled
        }
        let (root, files) = builder.finish()
        return Scan(root: root, files: files, volume: Volume(path: path))
    }

    /// The groups of identical files worth showing: copies that apps or builds own never are.
    static func duplicates(among files: [FileInfo]) async -> [[FileInfo]] {
        let candidates = files.filter { file in !isOwnedByAppOrBuild(file.path) }
        return await DuplicateFinder.confirmed(DuplicateFinder.sameSizeGroups(candidates))
    }

    /// Apps keep their own copies in a Library (Safari's blobs, Mail's attachments), and build
    /// output sits beside its source; removing either copy loses data or comes back.
    static func isOwnedByAppOrBuild(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        let appData = [home + "/Library/", "/Library/"]
        let buildFolders: Set<Substring> = [
            "build", ".build", "dist", "node_modules", "vendor", "DerivedData",
        ]
        return appData.contains(where: path.hasPrefix)
            || path.split(separator: "/").dropLast().contains(where: buildFolders.contains)
    }
}

/// Builds the folder tree while fts walks the disk. Hard links to one file count once.
nonisolated private struct TreeBuilder {
    private var openFolders: [Folder]
    private var files: [FileInfo] = []
    /// Device and file number of every file with more than one link; hard links to one file
    /// share both. Two numbers instead of a string: nothing to allocate per file.
    private var seenLinks: Set<SIMD2<UInt64>> = []

    init(root: String) { openFolders = [Folder(path: root)] }

    mutating func add(_ entry: UnsafeMutablePointer<FTSENT>) {
        let isBelowRoot = entry.pointee.fts_level > FTS_ROOTLEVEL
        switch FileTreeWalker.kind(of: entry) {
        case FTS_D where isBelowRoot:
            openFolders.append(Folder(path: FileTreeWalker.path(of: entry)))
        // An unreadable folder arrives as FTS_D first and as FTS_DNR instead of FTS_DP.
        case FTS_DP where isBelowRoot, FTS_DNR:
            closeFolder()
        case FTS_F:
            if let status = entry.pointee.fts_statp?.pointee, isFirstLink(status) {
                addFile(status, path: { FileTreeWalker.path(of: entry) })
            }
        default:
            break
        }
    }

    /// The tree and the big files, biggest first. An error can end the walk with folders still
    /// open; closing them keeps what was measured.
    mutating func finish() -> (Folder, [FileInfo]) {
        while openFolders.count > 1 { closeFolder() }
        openFolders[0].children.sort { first, second in first.bytes > second.bytes }
        return (openFolders[0], files.sorted { first, second in first.bytes > second.bytes })
    }

    private mutating func isFirstLink(_ status: stat) -> Bool {
        status.st_nlink < 2
            || seenLinks.insert(SIMD2(UInt64(UInt32(bitPattern: status.st_dev)), status.st_ino))
                .inserted
    }

    private mutating func addFile(_ status: stat, path: () -> String) {
        openFolders[openFolders.count - 1].bytes += FileTreeWalker.allocatedBytes(status)
        if Int64(status.st_size) >= Scan.smallestFileBytes {
            files.append(FileInfo(path: path(), bytes: Int64(status.st_size)))
        }
    }

    /// Ends the innermost open folder and adds it to its parent; small folders only add their
    /// size.
    private mutating func closeFolder() {
        guard openFolders.count > 1, var folder = openFolders.popLast() else { return }
        folder.children.sort { first, second in first.bytes > second.bytes }
        openFolders[openFolders.count - 1].bytes += folder.bytes
        if folder.bytes >= Scan.smallestFolderBytes {
            // Only for listed folders: Finder's name costs a lookup, and most folders are small.
            folder.name = FileManager.default.displayName(atPath: folder.path)
            openFolders[openFolders.count - 1].children.append(folder)
        }
    }
}

/// The volume a folder lies on: how big it is and how much is free.
nonisolated struct Volume: Sendable, Codable {
    /// As Finder names it, such as "Macintosh HD".
    let name: String
    let totalBytes: Int64
    /// Includes what macOS can delete on its own when space runs out, as Finder counts it.
    let availableBytes: Int64

    /// Less than a tenth free: macOS slows down and updates fail.
    var isLow: Bool { availableBytes * 10 < totalBytes }
}

nonisolated extension Volume {
    init(path: String) {
        let values = try? URL(filePath: path)
            .resourceValues(forKeys: [
                .volumeLocalizedNameKey, .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
            ])
        name = values?.volumeLocalizedName ?? ""
        totalBytes = Int64(values?.volumeTotalCapacity ?? 0)
        availableBytes = values?.volumeAvailableCapacityForImportantUsage ?? 0
    }
}

/// The last scan on disk, so the next start shows it at once while a new one runs. It holds
/// paths from the user's disk and stays in the app's own folder.
nonisolated struct Snapshot: Codable, Sendable {
    private struct StoredFile: Codable {
        let path: String
        let bytes: Int64
    }

    let date: Date
    private let root: Folder
    private let files: [StoredFile]
    private let duplicates: [[StoredFile]]

    init(scan: Scan, duplicates: [[FileInfo]], date: Date) {
        self.date = date
        root = scan.root
        files = scan.files.map(Self.stored)
        self.duplicates = duplicates.map { group in group.map(Self.stored) }
    }

    var duplicateGroups: [[FileInfo]] { duplicates.map { group in group.map(Self.fileInfo) } }

    /// The stored scan with the volume as it is now: free space changes faster than folders.
    func scan(volume: Volume) -> Scan {
        Scan(root: root, files: files.map(Self.fileInfo), volume: volume)
    }

    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save() {
        try? FileManager.default.createDirectory(
            at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "local.storage-manager/last-scan.json")
    }

    private static func stored(_ file: FileInfo) -> StoredFile {
        StoredFile(path: file.path, bytes: file.bytes)
    }

    private static func fileInfo(_ file: StoredFile) -> FileInfo {
        FileInfo(path: file.path, bytes: file.bytes)
    }
}

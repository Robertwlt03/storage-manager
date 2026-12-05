import FileTreeKit
import Foundation
import Testing

@testable import StorageManager

/// Every test that touches the disk works in a temporary folder of its own, never the user's.
struct StorageManagerTests {
    private static let big = Scan.smallestFileBytes

    @Test("Copies that apps keep or builds make are never offered as duplicates")
    func appDataAndBuildOutputAreSkipped() {
        let home = "/Users/demo"
        let skipped = [
            home + "/Library/Containers/blob", "/Library/Caches/blob",
            "/Projects/app/node_modules/lib.a", "/Projects/app/.build/debug/App",
            "/Projects/site/dist/video.mp4", "/Projects/app/build/out", "/Projects/php/vendor/x",
            home + "/Library/Developer/Xcode/DerivedData/App/Build/x",
        ]
        let kept = [home + "/Movies/build.mov", "/Projects/build", home + "/LibraryNotes/x"]
        #expect(skipped.filter { path in !Scan.isOwnedByAppOrBuild(path, home: home) }.isEmpty)
        #expect(kept.filter { path in Scan.isOwnedByAppOrBuild(path, home: home) }.isEmpty)
    }

    @Test("A walk sums folders like du, lists big files once and folds small folders in")
    func walkBuildsTheTree() throws {
        let root = try temporaryFolder()
        try makeFile(root + "/media/movie.mov", bytes: Self.big)
        try FileManager.default.linkItem(atPath: root + "/media/movie.mov", toPath: root + "/link")
        try makeFile(root + "/docs/report.pdf", bytes: 2_000_000, sparse: false)
        try makeFile(root + "/tiny/note.txt", bytes: 1, sparse: false)

        let scan = Scan.walk(root)

        #expect(scan.files.count == 1)  // the movie or its hard link, never both
        #expect(scan.root.children.map(\.name) == ["docs"])
        let docs = try #require(scan.root.children.first)
        #expect(scan.root.bytes > docs.bytes)  // the movie and the tiny folder count too
    }

    @Test("The duplicate search finds equal files but leaves build output out")
    func duplicatesSkipBuildOutput() async throws {
        let root = try temporaryFolder()
        let paths = [root + "/a.mov", root + "/b/a.mov", root + "/build/a.mov"]
        for path in paths { try makeFile(path, bytes: Self.big) }

        let groups = await Scan.duplicates(among: Scan.walk(root).files)

        #expect(groups.map { group in Set(group.map(\.path)) } == [Set(paths.dropLast())])
    }

    @Test("Opening a path finds its folder, or the deepest listed one above it")
    @MainActor func folderAtPath() {
        let movies = Demo.scan.root.children[0]
        #expect(Demo.scan.root.folder(at: movies.children[0].path) == movies.children[0])
        #expect(Demo.scan.root.folder(at: movies.path + "/tiny/deeper") == movies)
        #expect(Demo.scan.root.folder(at: "/elsewhere") == Demo.scan.root)
    }

    @Test("Space counts as low below a tenth free")
    func lowSpace() {
        #expect(Volume(name: "", totalBytes: 1_000, availableBytes: 99).isLow)
        #expect(!Volume(name: "", totalBytes: 1_000, availableBytes: 100).isLow)
    }

    @Test("Clean-up offers only what apps make again, and never links or macOS's caches")
    func cleanupFindsWhatCanGo() throws {
        let home = try temporaryFolder()
        let outside = try temporaryFolder()
        for path in [
            "/Library/Caches/com.example.app/data", "/Library/Caches/com.apple.Safari/data",
            "/Library/Caches/com.example.running/data", "/Library/Caches/Homebrew/package",
            "/Library/Caches/Yarn/v6/x", "/Library/Caches/org.swift.swiftpm/manifests/x",
            "/.gradle/caches/modules-2/x",
            "/Library/Developer/Xcode/DerivedData/App-abc/x",
            "/Library/Developer/Xcode/iOS DeviceSupport/18.0/x", "/Library/Logs/App/log",
            "/Downloads/App.dmg", "/Downloads/notes.txt",
        ] {
            try makeFile(home + path, bytes: 4_096, sparse: false)
        }
        try makeFile(outside + "/kept", bytes: 4_096, sparse: false)
        try FileManager.default.createSymbolicLink(
            atPath: home + "/Library/Caches/link", withDestinationPath: outside)

        let found = Cleanup.scan(home: home, running: ["com.example.running"])
        let names = Dictionary(
            uniqueKeysWithValues: found.map { cleanable in
                (cleanable.kind, cleanable.items.map(\.lastPathComponent).sorted())
            })

        #expect(names[.appCaches] == ["com.example.app"])
        #expect(names[.packageCaches] == ["manifests", "modules-2", "package", "v6"])
        #expect(names[.xcodeBuilds] == ["App-abc"])
        #expect(names[.deviceSupport] == ["18.0"])
        #expect(names[.logs] == ["App"])
        #expect(names[.installers] == ["App.dmg"])
    }

    @Test("Only items lying directly in their kind's folder may go to the Trash")
    func onlyAllowedItemsMove() throws {
        let home = try temporaryFolder()
        let builds = home + "/Library/Developer/Xcode/DerivedData"
        try makeFile(builds + "/App-abc/x", bytes: 1)
        try makeFile(home + "/Documents/thesis.pages", bytes: 1)
        try FileManager.default.createSymbolicLink(
            atPath: builds + "/link", withDestinationPath: home + "/Documents")
        let allowed = { (path: String) in
            Cleanup.isAllowed(URL(filePath: path), kind: .xcodeBuilds, home: home)
        }

        #expect(allowed(builds + "/App-abc"))
        #expect(!allowed(builds + "/App-abc/x"))  // not directly in the folder
        #expect(!allowed(builds + "/link"))
        #expect(!allowed(builds + "/gone"))
        #expect(!allowed(home + "/Documents/thesis.pages"))
        // Folders with a space or below a hidden folder are allowed like any other.
        try makeFile(home + "/Library/Developer/Xcode/iOS DeviceSupport/18.0/x", bytes: 1)
        try makeFile(home + "/.gradle/caches/modules-2/x", bytes: 1)
        let support = URL(filePath: home + "/Library/Developer/Xcode/iOS DeviceSupport/18.0")
        #expect(Cleanup.isAllowed(support, kind: .deviceSupport, home: home))
        let packages = URL(filePath: home + "/.gradle/caches/modules-2")
        #expect(Cleanup.isAllowed(packages, kind: .packageCaches, home: home))
    }

    @Test("A stored scan comes back as it was")
    @MainActor func snapshotRoundTrip() throws {
        let snapshot = Snapshot(scan: Demo.scan, duplicates: Demo.duplicates, date: .now)
        let back = try JSONDecoder()
            .decode(
                Snapshot.self, from: try JSONEncoder().encode(snapshot))

        #expect(back.scan(volume: Demo.scan.volume).root == Demo.scan.root)
        #expect(back.scan(volume: Demo.scan.volume).files == Demo.scan.files)
        #expect(back.duplicateGroups == Demo.duplicates)
    }

    @Test("German and English have the same texts")
    func translationsMatch() throws {
        let resources = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../Resources")
        let keys = try ["en", "de"]
            .map { language in
                let table = resources.appending(path: "\(language).lproj/Localizable.strings")
                return Set(try #require(NSDictionary(contentsOf: table)).allKeys.map { "\($0)" })
            }
        #expect(keys[0] == keys[1])
        #expect(!keys[0].isEmpty)
    }

    /// A new, empty folder below the system's temporary folder, with symlinks resolved so its
    /// paths match what the walk reports.
    private func temporaryFolder() throws -> String {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (folder.resolvingSymlinksInPath().path(percentEncoded: false) as NSString)
            .standardizingPath
    }

    /// Writes a file and its folders; with `sparse` it holds zeros that take almost no space.
    private func makeFile(_ path: String, bytes: Int64, sparse: Bool = true) throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: path, contents: sparse ? nil : Data(count: Int(bytes)))
        let handle = try #require(FileHandle(forWritingAtPath: path))
        try handle.truncate(atOffset: UInt64(bytes))
        try handle.close()
    }
}

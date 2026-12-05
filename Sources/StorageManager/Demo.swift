import FileTreeKit

/// Made-up data for screenshots and look checks: nothing in it exists on any disk.
enum Demo {
    private static let gigabyte: Int64 = 1_000_000_000
    private static let home = "/Users/demo"

    static let duplicates: [[FileInfo]] = [
        [
            FileInfo(path: home + "/Movies/Holiday.mov", bytes: 4 * gigabyte),
            FileInfo(path: home + "/Downloads/Holiday.mov", bytes: 4 * gigabyte),
        ],
        [
            FileInfo(path: home + "/Downloads/Installer.dmg", bytes: gigabyte),
            FileInfo(path: home + "/Desktop/Installer copy.dmg", bytes: gigabyte),
            FileInfo(path: home + "/Documents/Old/Installer.dmg", bytes: gigabyte),
        ],
    ]

    static let cleanups = [
        Cleanable(kind: .appCaches, items: [], bytes: 3 * gigabyte),
        Cleanable(kind: .xcodeBuilds, items: [], bytes: 9 * gigabyte),
        Cleanable(kind: .deviceSupport, items: [], bytes: 5 * gigabyte),
        Cleanable(kind: .packageCaches, items: [], bytes: 2 * gigabyte),
        Cleanable(kind: .logs, items: [], bytes: gigabyte),
        Cleanable(kind: .installers, items: [], bytes: 3 * gigabyte),
    ]
    static let simulators = UnavailableSimulators(count: 4, bytes: 6 * gigabyte)
    static let trashBytes = 2 * gigabyte

    static let scan = Scan(
        root: folder(
            "", 420,
            [
                folder(
                    "/Movies", 160,
                    [folder("/Movies/Projects", 90), folder("/Movies/Exports", 46)]),
                folder(
                    "/Library", 110,
                    [folder("/Library/Caches", 38), folder("/Library/Mail", 30)]),
                folder(
                    "/Documents", 70,
                    [folder("/Documents/Old", 24), folder("/Documents/Invoices", 9)]),
                folder("/Downloads", 48),
                folder("/Music", 22),
                folder("/Desktop", 10),
            ]),
        files: [
            FileInfo(path: home + "/Movies/Projects/Wedding.fcpbundle", bytes: 38 * gigabyte),
            FileInfo(path: home + "/Movies/Exports/Trailer 4K.mov", bytes: 12 * gigabyte),
            FileInfo(path: home + "/Documents/Old/Backup.zip", bytes: 7 * gigabyte),
        ] + duplicates.joined(),
        volume: Volume(
            name: "Macintosh HD", totalBytes: 1_000 * gigabyte, availableBytes: 62 * gigabyte)
    )

    private static func folder(_ path: String, _ gigabytes: Int64, _ children: [Folder] = [])
        -> Folder
    {
        Folder(path: home + path, bytes: gigabytes * gigabyte, children: children)
    }
}

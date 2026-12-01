import FileTreeKit
import SunburstChart
import SwiftUI

/// The disk at a glance, laid out like System Settings › Storage: a bar of where the space goes,
/// the biggest folders, and what could be tidied.
struct OverviewPage: View {
    private static let biggestFolderCount = 5
    let scan: Scan
    let duplicates: [[FileInfo]]?
    /// Nil while the clean-up is still measured.
    let cleanups: [Cleanable]?
    /// Switches the window to another page.
    let show: (Page) -> Void

    var body: some View {
        let folders = Array(scan.root.children.prefix(Self.biggestFolderCount))
        Form {
            Section {
                DiskBar(volume: scan.volume, folders: folders)
                if scan.volume.isLow { lowSpace }
            }
            Section("overview.biggestFolders") {
                ForEach(folders.indices, id: \.self) { index in folderTile(folders[index], index) }
            }
            Section("overview.tidy") { tidyRows }
        }
        .formStyle(.grouped)
    }

    private var lowSpace: some View {
        LabeledContent {
            Button("page.cleanup") { show(.cleanup) }
        } label: {
            Label("overview.lowSpace", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    @ViewBuilder private var tidyRows: some View {
        pageRow(.cleanup, title: Text("page.cleanup"), symbol: "sparkles", color: .purple) {
            cleanupSize
        }
        pageRow(.largeFiles, title: Text("page.largeFiles"), symbol: "doc.fill", color: .orange) {
            sizeText(scan.files.map(\.bytes).reduce(0, +))
        }
        pageRow(
            .duplicates, title: Text("overview.freeableByDuplicates"), symbol: "doc.on.doc.fill",
            color: .blue
        ) { spareSize }
    }

    /// A row that opens `page`, with a chevron as System Settings shows it.
    private func pageRow(
        _ page: Page, title: Text, symbol: String, color: Color,
        @ViewBuilder value: () -> some View
    ) -> some View {
        Button {
            show(page)
        } label: {
            TileRow(title: title, symbol: symbol, color: color) {
                value()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    .accessibilityHidden(true)  // a button says it opens
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// What one click on the Clean Up page frees: the kinds ticked from the start.
    @ViewBuilder private var cleanupSize: some View {
        if let cleanups {
            sizeText(
                cleanups.filter(\.kind.isPreselected).map(\.bytes).reduce(0, +))
        } else {
            ProgressView().controlSize(.small)
        }
    }

    @ViewBuilder private var spareSize: some View {
        if let duplicates {
            sizeText(DuplicateFinder.spareBytes(duplicates))
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

/// The disk as one bar: a piece per folder in the colors of its rings, the rest of the used
/// space in gray, the free space empty, and a legend below.
private struct DiskBar: View {
    private struct Piece {
        let name: Text
        let bytes: Int64
        let color: Color
    }

    let volume: Volume
    let folders: [Folder]
    @State private var driveIcon: NSImage?

    var body: some View {
        let used = volume.totalBytes - volume.availableBytes
        let other = max(used - folders.map(\.bytes).reduce(0, +), 0)
        let pieces =
            folders.indices.map { index in
                Piece(
                    name: Text(verbatim: folders[index].name), bytes: folders[index].bytes,
                    color: branchColor(index))
            } + [Piece(name: Text("overview.other"), bytes: other, color: .gray)]
        VStack(alignment: .leading, spacing: 10) {
            header
            GeometryReader { geometry in bar(pieces, width: geometry.size.width) }
                .frame(height: 16)
                .background(.quaternary)
                .clipShape(.rect(cornerRadius: 4))
                .accessibilityHidden(true)  // the header and the legend say the same
            legend(pieces)
        }
        .padding(.vertical, 4)
    }

    /// Finder's icon of the startup drive, read off the main thread; as data, since an image
    /// can't cross threads.
    private static func startupDriveIcon() async -> NSImage? {
        let data = await Task.detached { NSWorkspace.shared.icon(forFile: "/").tiffRepresentation }
            .value
        return data.flatMap(NSImage.init(data:))
    }

    /// The drive's icon and name, and how much of it is free, as Finder shows a volume.
    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: driveIcon ?? NSImage())
                .resizable()
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)  // the name says it
                .task { driveIcon = await Self.startupDriveIcon() }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: volume.name).font(.title3.bold())
                Text(
                    "overview.availableOf \(byteText(volume.availableBytes)) \(byteText(volume.totalBytes))"
                )
                .foregroundStyle(.secondary)
            }
        }
    }

    /// Folder sizes count clones per copy, so together they can top the used space; the bar then
    /// scales to them, so every piece fits.
    private func bar(_ pieces: [Piece], width: Double) -> some View {
        let whole = Double(max(volume.totalBytes, pieces.map(\.bytes).reduce(0, +), 1))
        return HStack(spacing: 1) {
            ForEach(pieces.indices, id: \.self) { index in
                pieces[index].color
                    .frame(
                        width: width * Double(pieces[index].bytes) / whole)
            }
        }
    }

    private func legend(_ pieces: [Piece]) -> some View {
        HStack(spacing: 14) {
            ForEach(pieces.indices, id: \.self) { index in legendItem(pieces[index]) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func legendItem(_ piece: Piece) -> some View {
        Label {
            piece.name
        } icon: {
            Circle().fill(piece.color).frame(width: 8, height: 8)
        }
    }
}

/// The scanned folder as rings; a click on a ring or a row opens that folder.
struct FoldersPage: View {
    let root: Folder
    /// The folder shown in the middle; nil for `root`. Search results can set it.
    @Binding var openPath: String?

    var body: some View {
        let open = root.folder(at: openPath ?? root.path)
        HSplitView {
            SunburstChart(
                root: open, children: \.children, value: { folder in Double(folder.bytes) },
                label: \.name,
                detail: { folder in byteText(folder.bytes) },
                onSelect: { folder in openPath = folder.path }
            )
            .padding()
            .frame(minWidth: 320)
            List(open.children.indices, id: \.self) { index in row(open.children[index], index) }
                .listStyle(.inset)
                .frame(minWidth: 260)
        }
        .navigationSubtitle((open.path as NSString).abbreviatingWithTildeInPath)
        .toolbar {
            Button("folders.up", systemImage: "chevron.up") {
                openPath = (open.path as NSString).deletingLastPathComponent
            }
            .disabled(open.path == root.path)
        }
    }

    private func row(_ folder: Folder, _ index: Int) -> some View {
        folderButton(folder, color: branchColor(index)) { openPath = folder.path }
    }
}

/// A row of the Large Files table: Table wants identifiable rows with the values its columns
/// sort by.
nonisolated private struct LargeFileRow: Identifiable, Sendable {
    let file: FileInfo
    /// Worked out once, not in every comparison of a sort.
    let name: String
    let folder: String
    var id: String { file.path }
    var bytes: Int64 { file.bytes }

    init(_ file: FileInfo) {
        self.file = file
        name = (file.path as NSString).lastPathComponent
        folder = folderText(file.path)
    }
}

/// The big files as a Finder-like table: from a chosen size up, sortable, each with its share
/// of all shown; a double click shows a file in Finder.
struct LargeFilesPage: View {
    /// The sizes to start from; the scan keeps nothing below the first.
    private static let smallestSizes: [Int64] = [
        Scan.smallestFileBytes, 100_000_000, 1_000_000_000,
    ]

    let files: [FileInfo]
    @State private var selection = Set<String>()
    @State private var smallest = Self.smallestSizes[0]
    @State private var sortOrder = [KeyPathComparator(\LargeFileRow.bytes, order: .reverse)]

    var body: some View {
        let rows = files.filter { file in file.bytes >= smallest }.map(LargeFileRow.init)
            .sorted(using: sortOrder)
        let total = rows.map(\.bytes).reduce(0, +)
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("file.name", value: \.name) { row in FileLabel(path: row.file.path) }
            TableColumn("file.folder", value: \.folder) { row in
                Text(verbatim: row.folder).foregroundStyle(.secondary)
            }
            TableColumn("file.size", value: \.bytes) { row in sizeText(row.bytes) }
                .width(min: 70, ideal: 80, max: 100)
                .alignment(.trailing)
            TableColumn("file.share") { row in ShareBar(share: Double(row.bytes) / Double(total)) }
                .width(min: 110, ideal: 160)
        }
        .contextMenu(forSelectionType: String.self) { paths in
            Button("file.showInFinder") { showInFinder(paths) }
        } primaryAction: { paths in
            showInFinder(paths)
        }
        .navigationSubtitle(Text("largeFiles.summary \(rows.count) \(byteText(total))"))
        .toolbar { sizePicker }
        .overlay {
            if rows.isEmpty { ContentUnavailableView("largeFiles.none", systemImage: "doc") }
        }
    }

    private var sizePicker: some View {
        Picker("largeFiles.atLeast", selection: $smallest) {
            ForEach(Self.smallestSizes, id: \.self) { size in
                Text("largeFiles.from \(byteText(size))").tag(size)
            }
        }
    }
}

/// A part of the whole as a bar and a percentage.
private struct ShareBar: View {
    let share: Double

    var body: some View {
        HStack {
            ProgressView(value: share)
            Text(share, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

/// Files with the same content, by group; copies that apps or builds own are left out.
struct DuplicatesPage: View {
    let groups: [[FileInfo]]?

    var body: some View {
        if let groups {
            form(groups)
        } else {
            ProgressView("duplicates.searching")
        }
    }

    private func form(_ groups: [[FileInfo]]) -> some View {
        Form {
            Section {
                TileRow(
                    title: Text("overview.freeableByDuplicates"), symbol: "doc.on.doc.fill",
                    color: .blue
                ) { sizeText(DuplicateFinder.spareBytes(groups)) }
            }
            ForEach(groups, id: \.first?.path, content: section)
        }
        .formStyle(.grouped)
        .overlay {
            if groups.isEmpty {
                ContentUnavailableView("duplicates.none", systemImage: "doc.on.doc")
            }
        }
    }

    private func section(_ group: [FileInfo]) -> some View {
        Section("duplicates.copies \(group.count)") {
            ForEach(group, id: \.path, content: FileRow.init)
        }
    }
}

/// A folder's row, its tile in the color of the `index`th branch of the rings.
private func folderTile(_ folder: Folder, _ index: Int) -> some View {
    TileRow(title: Text(verbatim: folder.name), symbol: "folder.fill", color: branchColor(index)) {
        sizeText(folder.bytes)
    }
}

/// A folder's row that does `action` when clicked anywhere on it.
func folderButton(_ folder: Folder, color: Color, action: @escaping () -> Void)
    -> some View
{
    Button(action: action) {
        TileRow(title: Text(verbatim: folder.name), symbol: "folder.fill", color: color) {
            sizeText(folder.bytes)
        }
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
}

/// The color of the `index`th child in the rings, so a folder looks the same on every page.
private func branchColor(_ index: Int) -> Color {
    let colors = SunburstChart<Folder>.defaultColors
    return colors[index % colors.count]
}

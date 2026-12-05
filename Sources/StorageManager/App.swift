import AppKit
import FileTreeKit
import SwiftUI
import UniformTypeIdentifiers

/// Launch arguments: `-demo YES` shows made-up data, `-pane folders` opens that page, `-search`
/// starts with that search text.
@main struct StorageManagerApp: App {
    @State private var model = Model(demo: UserDefaults.standard.bool(forKey: "demo"))

    var body: some Scene {
        Window(Text(verbatim: "Storage Manager"), id: "main") {
            RootView(model: model)
        }
    }
}

/// The pages of the sidebar. A raw value is the page's `-pane` argument and, after `page.`, its
/// title's key in `Localizable.strings` (`.help` adds its tooltip), so renaming a case means
/// changing both.
enum Page: String, Identifiable {
    case overview, folders, cleanup, largeFiles, duplicates

    /// The pages at the top of the sidebar, then those under "Make Room".
    static let top: [Page] = [.overview, .folders]
    static let makeRoom: [Page] = [.cleanup, .largeFiles, .duplicates]

    var id: Self { self }
    var title: LocalizedStringKey { LocalizedStringKey("page." + rawValue) }
    var help: LocalizedStringKey { LocalizedStringKey("page." + rawValue + ".help") }
    var symbol: String {
        switch self {
        case .overview: "internaldrive"
        case .folders: "chart.pie"
        case .cleanup: "sparkles"
        case .largeFiles: "doc"
        case .duplicates: "doc.on.doc"
        }
    }
}

struct RootView: View {
    private static let launchQuery = UserDefaults.standard.string(forKey: "search") ?? ""
    let model: Model
    @State private var page: Page? =
        UserDefaults.standard.string(forKey: "pane").flatMap(Page.init) ?? .overview
    /// The folder the Folders page shows; nil for the home folder.
    @State private var openPath: String?
    @State private var query = Self.launchQuery
    /// The query once typing pauses: a search over every folder takes tens of milliseconds, too
    /// long for each key.
    @State private var settledQuery = Self.launchQuery

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.top, content: sidebarRow)
                Section("sidebar.makeRoom") { ForEach(Page.makeRoom, content: sidebarRow) }
            }
            .safeAreaInset(edge: .bottom) { ScanStatus(model: model) }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            if let scan = model.scan {
                detail(scan).navigationTitle(isSearching ? "search.title" : page?.title ?? "")
            } else {
                ProgressView("scan.running")
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text("search.prompt"))
        .task(id: query) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            // A newer key cancels the wait and starts its own.
            if !Task.isCancelled { settledQuery = query }
        }
    }

    /// Cleared text leaves the search at once; new text shows results once typing pauses.
    private var isSearching: Bool { !query.isEmpty && !settledQuery.isEmpty }

    private func sidebarRow(_ page: Page) -> some View {
        Label(page.title, systemImage: page.symbol).help(page.help)
    }

    @ViewBuilder private func detail(_ scan: Scan) -> some View {
        if isSearching {
            SearchPage(scan: scan, query: settledQuery, openFolder: open)
        } else {
            switch page ?? .overview {
            case .overview:
                OverviewPage(
                    scan: scan, duplicates: model.duplicates, cleanups: model.cleaner.cleanups
                ) { shown in page = shown }
            case .folders: FoldersPage(root: scan.root, openPath: $openPath)
            case .cleanup: CleanupPage(cleaner: model.cleaner, cleanedUp: model.cleanedUp)
            case .largeFiles: LargeFilesPage(files: scan.files)
            case .duplicates: DuplicatesPage(groups: model.duplicates)
            }
        }
    }

    private func open(_ folder: Folder) {
        openPath = folder.path
        page = .folders
        query = ""
    }
}

/// The foot of the sidebar: when the shown numbers were measured, and a button to measure again.
private struct ScanStatus: View {
    let model: Model

    var body: some View {
        HStack {
            if model.isScanning {
                ProgressView().controlSize(.small)
                measuringText
            } else if let scannedAt = model.scannedAt {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .accessibilityHidden(true)  // the text says it
                Text("scan.measuredAt \(scannedAt.formatted(date: .omitted, time: .shortened))")
            }
            Spacer()
            Button("scan.again", systemImage: "arrow.clockwise", action: model.rescan)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(model.isDemo || model.isScanning)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(12)
    }

    /// While a new scan runs, the numbers of the last one stay and say how old they are.
    private var measuringText: Text {
        guard let scannedAt = model.scannedAt else { return Text("scan.measuring") }
        return Text("scan.updating \(scannedAt.formatted(date: .omitted, time: .shortened))")
    }
}

/// A file's icon, name and folder and its size; its context menu shows it in Finder.
struct FileRow: View {
    let file: FileInfo

    var body: some View {
        LabeledContent {
            sizeText(file.bytes)
        } label: {
            FileLabel(path: file.path, showsFolder: true)
        }
        .contextMenu {
            Button("file.showInFinder") { showInFinder([file.path]) }
        }
    }
}

/// A file's name, and its folder below it if asked, beside Finder's icon for its type; the icon
/// comes from the extension alone, so the file is never read.
struct FileLabel: View {
    let path: String
    var showsFolder = false

    var body: some View {
        Label {
            Text(verbatim: (path as NSString).lastPathComponent)
            if showsFolder { Text(verbatim: folderText(path)) }
        } icon: {
            Image(nsImage: NSWorkspace.shared.icon(for: type)).resizable()
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)  // the name says it
        }
    }

    private var type: UTType {
        UTType(filenameExtension: (path as NSString).pathExtension) ?? .data
    }
}

/// A row as System Settings shows it: a title, and a line below it if given, beside a white
/// symbol on a colored rounded square, and a value on the right.
struct TileRow<Value: View>: View {
    let title: Text
    var detail: Text?
    let symbol: String
    let color: Color
    @ViewBuilder let value: Value

    var body: some View {
        LabeledContent {
            value
        } label: {
            Label {
                titles
            } icon: {
                tile
            }
        }
    }

    @ViewBuilder private var titles: some View {
        title
        if let detail { detail.font(.caption).foregroundStyle(.secondary) }
    }

    private var tile: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(color.gradient, in: .rect(cornerRadius: 5))
            .accessibilityHidden(true)  // the title says it
    }
}

/// The folder a file lies in, with `~` for the home folder.
nonisolated func folderText(_ path: String) -> String {
    ((path as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
}

func showInFinder(_ paths: Set<String>) {
    NSWorkspace.shared.activateFileViewerSelecting(paths.map { path in URL(filePath: path) })
}

/// A size in bytes as Finder shows it, such as "4 GB".
func byteText(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

func sizeText(_ bytes: Int64) -> Text { Text(bytes, format: .byteCount(style: .file)) }

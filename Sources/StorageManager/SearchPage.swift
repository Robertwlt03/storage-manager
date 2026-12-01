import FileTreeKit
import SwiftUI

/// Folders and big files whose name holds the search text; a folder opens on the Folders page.
struct SearchPage: View {
    /// Enough to find something; a few letters can match thousands of folders.
    private static let resultLimit = 200

    let scan: Scan
    let query: String
    let openFolder: (Folder) -> Void

    var body: some View {
        let folders = scan.root.children.flatMap(\.withDescendants)
            .filter { folder in folder.name.localizedStandardContains(query) }
            .prefix(Self.resultLimit)
        let files = scan.files
            .filter { file in
                (file.path as NSString).lastPathComponent.localizedStandardContains(query)
            }
            .prefix(Self.resultLimit)
        Form {
            folderSection(folders)
            fileSection(files)
        }
        .formStyle(.grouped)
        .overlay {
            if folders.isEmpty && files.isEmpty { ContentUnavailableView.search(text: query) }
        }
    }

    @ViewBuilder private func folderSection(_ folders: ArraySlice<Folder>) -> some View {
        if !folders.isEmpty {
            Section("search.folders") { ForEach(folders, content: folderRow) }
        }
    }

    @ViewBuilder private func fileSection(_ files: ArraySlice<FileInfo>) -> some View {
        if !files.isEmpty {
            Section("search.files") { ForEach(files, id: \.path, content: FileRow.init) }
        }
    }

    private func folderRow(_ folder: Folder) -> some View {
        folderButton(folder, color: .blue) { openFolder(folder) }
            .help(Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath))
    }
}

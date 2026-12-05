import SwiftUI

/// Things apps make again on their own, ticked, and one button that moves them to the Trash;
/// what went there can be put back. Emptying the Trash and removing simulators ask first.
struct CleanupPage: View {
    private enum Question: Identifiable {
        case emptyTrash, deleteSimulators
        var id: Self { self }
    }

    let cleaner: Cleaner
    /// Measures again after anything changed on disk; true when it freed space.
    let cleanedUp: (_ freedSpace: Bool) -> Void
    @State private var picked = Set(CleanupKind.allCases.filter(\.isPreselected))
    @State private var question: Question?

    var body: some View {
        if let cleanups = cleaner.cleanups {
            form(cleanups)
        } else {
            ProgressView("cleanup.measuring")
        }
    }

    private func form(_ cleanups: [Cleanable]) -> some View {
        let pickedBytes = cleanups.filter { cleanable in picked.contains(cleanable.kind) }
            .map(\.bytes).reduce(0, +)
        return Form {
            Section {
                ForEach(cleanups, content: pickRow)
            } header: {
                Text("cleanup.intro")
            } footer: {
                trashButton(pickedBytes)
            }
            if cleaner.movedBytes > 0 { Section { result } }
            Section("cleanup.more") { moreRows }
        }
        .formStyle(.grouped)
        .disabled(cleaner.isWorking)
        .confirmationDialog(
            Text(question == .emptyTrash ? "cleanup.emptyTrash.ask" : "cleanup.simulators.ask"),
            isPresented: Binding(get: { question != nil }, set: { _ in question = nil }),
            presenting: question, actions: answer
        ) { _ in
            Text("cleanup.cannotUndo")
        }
    }

    private func pickRow(_ cleanup: Cleanable) -> some View {
        let kind = cleanup.kind
        return HStack {
            Toggle(
                isOn: Binding(
                    get: { picked.contains(kind) }, set: { isPicked in pick(kind, isPicked) })
            ) {
                Text(LocalizedStringKey("cleanup." + kind.rawValue))
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            TileRow(
                title: Text(LocalizedStringKey("cleanup." + kind.rawValue)),
                detail: Text(LocalizedStringKey("cleanup." + kind.rawValue + ".detail")),
                symbol: Self.symbol(kind), color: Self.color(kind)
            ) { sizeText(cleanup.bytes) }
        }
    }

    private func trashButton(_ bytes: Int64) -> some View {
        HStack {
            Spacer()
            Button("cleanup.moveToTrash \(byteText(bytes))") {
                run(freedSpace: false) { await cleaner.moveToTrash(picked) }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(bytes == 0)
        }
    }

    private var result: some View {
        LabeledContent {
            Button("cleanup.putBack") { run(freedSpace: false) { await cleaner.putBack() } }
        } label: {
            Label("cleanup.moved \(byteText(cleaner.movedBytes))", systemImage: "trash")
            Text("cleanup.freeAfterEmptying")
        }
    }

    @ViewBuilder private var moreRows: some View {
        TileRow(title: Text("cleanup.trash"), symbol: "trash.fill", color: .gray) {
            if let trashBytes = cleaner.trashBytes { sizeText(trashBytes) }
            Button("cleanup.emptyTrash") { question = .emptyTrash }
                .disabled(cleaner.trashBytes == 0)
        }
        if let simulators = cleaner.simulators {
            TileRow(
                title: Text("cleanup.simulators"),
                detail: Text("cleanup.simulators.detail \(simulators.count)"),
                symbol: "iphone", color: .indigo
            ) {
                sizeText(simulators.bytes)
                Button("cleanup.remove") { question = .deleteSimulators }
            }
        }
    }

    @ViewBuilder private func answer(_ question: Question) -> some View {
        switch question {
        case .emptyTrash:
            Button("cleanup.emptyTrash", role: .destructive) {
                run(freedSpace: true) { await cleaner.emptyTrash() }
            }
        case .deleteSimulators:
            Button("cleanup.remove", role: .destructive) {
                run(freedSpace: true) { await cleaner.deleteSimulators() }
            }
        }
    }

    private func pick(_ kind: CleanupKind, _ isPicked: Bool) {
        if isPicked { picked.insert(kind) } else { picked.remove(kind) }
    }

    private func run(freedSpace: Bool, _ action: @escaping () async -> Void) {
        Task {
            await action()
            cleanedUp(freedSpace)
        }
    }

    private static func symbol(_ kind: CleanupKind) -> String {
        switch kind {
        case .appCaches: "archivebox.fill"
        case .xcodeBuilds: "hammer.fill"
        case .deviceSupport: "cable.connector"
        case .packageCaches: "shippingbox.fill"
        case .logs: "doc.text.fill"
        case .installers: "arrow.down.circle.fill"
        }
    }

    private static func color(_ kind: CleanupKind) -> Color {
        switch kind {
        case .appCaches: .purple
        case .xcodeBuilds: .blue
        case .deviceSupport: .teal
        case .packageCaches: .brown
        case .logs: .green
        case .installers: .orange
        }
    }
}

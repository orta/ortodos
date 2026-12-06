import Attodo
import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 320)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            ListView()
                .navigationTitle("")
        }
        .overlay {
            if store.quickFindShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.06)
                        .ignoresSafeArea()
                        .onTapGesture { store.quickFindShown = false }
                    QuickFind()
                        .padding(.top, 90)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: store.quickFindShown)
        .alert(
            "Couldn't make that change",
            isPresented: Binding(get: { store.refused != nil }, set: { if !$0 { store.refused = nil } })
        ) {
            Button("OK") { store.refused = nil }
        } message: {
            Text(store.refused ?? "")
        }
        .alert(
            "Move your to-dos to \(model.handle ?? "your account")?",
            isPresented: Binding(get: { model.offer != nil }, set: { if !$0 { model.offer = nil } })
        ) {
            Button("Move \(model.offer?.count ?? 0) To-Dos") { model.moveLocalTodos() }
            Button("Leave Them on This Mac", role: .cancel) { model.offer = nil }
        } message: {
            Text("You have \(model.offer?.count ?? 0) open to-do\(model.offer?.count == 1 ? "" : "s") on this Mac from before you signed in. Moving them adds them to your account's own to-dos, where they sync.")
        }
        .confirmationDialog("Empty the Trash?", isPresented: $store.confirmEmptyTrash) {
            Button("Empty Trash", role: .destructive) { store.emptyTrash() }
        } message: {
            Text("The to-dos in the Trash will be deleted for good, in every app that syncs them.")
        }
        .onAppear { store.undo = undoManager }
        .onChange(of: undoManager) { _, manager in store.undo = manager }
        .frame(minWidth: 720, minHeight: 460)
    }
}

/// Shown if the device on disk can't be read: it may hold unsent edits, so
/// the app doesn't start over.
struct LoadFailure: View {
    let message: String
    let file: URL?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text("Ortodos couldn't open your to-dos").font(.title2.bold())
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let file {
                Button("Show the File in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            }
        }
        .padding(40)
        .frame(minWidth: 520, minHeight: 320)
    }
}

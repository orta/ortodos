import Attodo
import SwiftUI

@main
struct OrtodosApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Ortodos", id: "main") {
            Group {
                if let store = model.store {
                    // Keyed by the store, so signing in or out starts the window afresh.
                    RootView().environment(store).id(ObjectIdentifier(store))
                } else if let failure = model.failure {
                    LoadFailure(message: failure, file: nil)
                } else {
                    ProgressView().frame(minWidth: 720, minHeight: 460)
                }
            }
            .environment(model)
            .task { await model.load() }
            // A sign-in in the browser comes back through io.orta:/ortodos/oauth.
            .onOpenURL { url in model.auth.handleRedirect(url) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 960, height: 640)
        .commands { OrtodosCommands(store: model.store) }

        Settings {
            if let store = model.store {
                SettingsView().environment(store).environment(model)
            }
        }
    }
}

struct OrtodosCommands: Commands {
    let store: Store?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New To-Do") { store?.newTodo() }
                .keyboardShortcut("n")
                .disabled(store?.list.newTodoWhen == nil)
        }
        CommandGroup(after: .newItem) {
            Button("Quick Find") { store?.quickFindShown = true }
                .keyboardShortcut("f")
            Divider()
            Button("Sync Now") { store?.syncNow() }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(store?.canSync != true)
        }
        // The When shortcuts take ⌘E and friends: the text Find menu goes.
        CommandGroup(replacing: .textEditing) {}

        CommandMenu("Items") {
            let inTrash = store?.list == .trash
            Button("Complete") { store?.toggleTargets() }
                .keyboardShortcut("k")
                .disabled(inTrash)
            Divider()
            ForEach([When.today, .evening, .anytime, .someday], id: \.self) { when in
                Button(when.title) { store?.scheduleTargets(when) }
                    .keyboardShortcut(when.shortcut!)
                    .disabled(inTrash)
            }
            Button("Tomorrow") { store?.scheduleTargets(.tomorrow) }
                .disabled(inTrash)
            Button("When…") { store?.whenPickerShown = true }
                .keyboardShortcut("s")
                .disabled(inTrash)
            Divider()
            if inTrash {
                Button("Put Back") { if let store { store.putBack(store.targets) } }
                Button("Delete Forever") { if let store { store.deleteForever(store.targets) } }
                Button("Empty Trash…") { store?.confirmEmptyTrash = true }
            } else {
                // Disabled while a card is open, so ⌘⌫ deletes text in it instead.
                Button("Move to Trash") { if let store { store.trash(store.targets) } }
                    .keyboardShortcut(.delete)
                    .disabled(store?.editing != nil || store?.draft != nil)
            }
        }

        CommandGroup(before: .sidebar) {
            ForEach(Array(ListID.fixed.prefix(6).enumerated()), id: \.offset) { index, list in
                Button(list.title) { store?.list = list }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Button("Trash") { store?.list = .trash }
            Divider()
        }
    }
}

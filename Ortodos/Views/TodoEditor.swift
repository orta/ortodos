import Attodo
import SwiftUI

/// A to-do opened as a card, Things-style: title, notes, and when. Changes
/// are saved as the card closes. With a draft, closing it with a title makes
/// the to-do.
struct TodoEditor: View {
    @Environment(Store.self) private var store
    private let row: Row?
    private let draft: Draft?
    @State private var title: String
    @State private var notes: String
    @State private var showWhen = false
    @FocusState private var focus: Field?

    private enum Field { case title, notes }

    init(row: Row) {
        self.row = row
        draft = nil
        _title = State(initialValue: row.title)
        _notes = State(initialValue: row.notes ?? "")
    }

    init(draft: Draft) {
        row = nil
        self.draft = draft
        _title = State(initialValue: "")
        _notes = State(initialValue: "")
    }

    private var space: String { row?.object.space ?? draft?.space ?? "" }

    /// A draft's text lives in the store, which makes the to-do when the card closes.
    private var titleText: Binding<String> {
        guard draft != nil else { return $title }
        return Binding(get: { store.draft?.title ?? "" }, set: { store.draft?.title = $0 })
    }

    private var notesText: Binding<String> {
        guard draft != nil else { return $notes }
        return Binding(get: { store.draft?.notes ?? "" }, set: { store.draft?.notes = $0 })
    }
    private var personal: Bool { space == (try? store.device.personalSpace()) }

    /// When it's scheduled, for the pill under the notes.
    private var when: When? {
        if let draft { return store.draft?.id == draft.id ? store.draft?.when : draft.when }
        if let row { return store.when(of: row.object) }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 10) {
                Checkbox(state: row?.state ?? "open", project: row?.object.isProject ?? false) {
                    guard let row else { return }
                    save()
                    store.toggle([row.object])
                }
                .padding(.top, 2.5)
                .disabled(row == nil)

                TextField("New To-Do", text: titleText)
                    .textFieldStyle(.plain)
                    .font(Theme.rowFont.weight(.medium))
                    .focused($focus, equals: .title)
                    .onSubmit { store.close() }
            }

            TextField("Notes", text: notesText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(1...20)
                .focused($focus, equals: .notes)
                .padding(.leading, 24)
                .padding(.top, 2)

            HStack(spacing: 10) {
                if let when, when != .anytime, when != .inbox {
                    WhenPill(when: when, date: row?.date) {
                        set(.anytime)
                    }
                } else if let date = row?.date, date > store.today {
                    WhenPill(when: .tomorrow, date: date) { set(.anytime) }
                }
                Spacer()
                Button {
                    showWhen.toggle()
                } label: {
                    Image(systemName: "calendar")
                }
                .help("When (⌘S)")
                .popover(isPresented: $showWhen, arrowEdge: .bottom) {
                    WhenPicker(personal: personal) { when in
                        showWhen = false
                        set(when)
                    }
                }
                if let row {
                    Button {
                        save()
                        store.trash([row.object])
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Move to Trash (⌘⌫)")
                }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .padding(.leading, 24)
            .padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.card)
                .shadow(color: .black.opacity(0.10), radius: 1, y: 0.5)
                .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
        )
        .padding(.vertical, 8)
        .padding(.horizontal, -4)
        .onAppear { focus = .title }
        .onDisappear(perform: save)
        .onExitCommand { store.close() }
        .onKeyPress(.return, phases: .down) { press in
            // ⌘Return closes the card from the notes too.
            guard press.modifiers.contains(.command) else { return .ignored }
            store.close()
            return .handled
        }
        .onChange(of: store.whenPickerShown) { _, shown in
            // ⌘S while a card is open shows the card's own popover.
            if shown {
                store.whenPickerShown = false
                showWhen = true
            }
        }
    }

    private func set(_ when: When) {
        if draft != nil {
            store.draft?.when = when
        } else if let row {
            save()
            store.schedule([row.object], when)
        }
    }

    /// Saves an open to-do's changes. A draft is saved by the store as it closes.
    private func save() {
        guard let row else { return }
        store.setTitle(row.object, title)
        store.setNotes(row.object, notes)
    }
}

/// A to-do's When, in a card, with a button to clear it.
private struct WhenPill: View {
    let when: When
    let date: String?
    let clear: () -> Void
    @Environment(Store.self) private var store

    private var label: String {
        if when == .tomorrow, let date, date > store.today {
            return LocalDay.days(from: store.today, to: date) == 1 ? "Tomorrow" : LocalDay.short(date)
        }
        return when.title
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: when.icon)
                .foregroundStyle(when.color)
                .font(.system(size: 10.5))
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
            Button(action: clear) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Clear")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

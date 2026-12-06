import Attodo
import SwiftUI

/// The list on the right: a big title, the rows in their sections, and the
/// bar along the bottom.
struct ListView: View {
    @Environment(Store.self) private var store
    @FocusState private var focused: Bool

    var body: some View {
        let list = store.list
        let sections = store.sections(of: list)
        let isEmpty = sections.allSatisfy(\.rows.isEmpty) && store.draft == nil

        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ListHeader(list: list)
                            .padding(.bottom, 14)
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                                SectionView(section: section, list: list, first: index == 0)
                            }
                            if let draft = store.draft, !placedInSections(draft, sections) {
                                TodoEditor(draft: draft).id(draft.id)
                            }
                        }
                    }
                    .padding(.leading, 30)
                    .padding(.trailing, 26)
                    .padding(.top, 30)
                    .padding(.bottom, 60)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.easeInOut(duration: 0.18), value: store.editing)
                    .animation(.easeInOut(duration: 0.18), value: store.draft?.id)
                }
                .background {
                    Theme.content
                        .onTapGesture {
                            store.close()
                            store.selection = []
                            focused = true
                        }
                }
                .overlay {
                    if isEmpty { EmptyList(list: list) }
                }
                .onChange(of: store.selection) { _, selection in
                    guard selection.count == 1, let ref = selection.first else { return }
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(ref) }
                }
            }
            BottomBar()
        }
        .background(Theme.content)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onChange(of: store.list) { focused = true }
        .onChange(of: store.editing) { _, editing in if editing == nil { focused = true } }
        .onChange(of: store.draft?.id) { _, draft in if draft == nil { focused = true } }
        .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
            guard !typing else { return .ignored }
            store.move(press.key == .upArrow ? -1 : 1, extend: press.modifiers.contains(.shift))
            return .handled
        }
        .onKeyPress(.return) {
            guard !typing, !store.targets.isEmpty else { return .ignored }
            store.openSelection()
            return .handled
        }
        .onKeyPress(.space) {
            guard !typing else { return .ignored }
            store.newTodo()
            return .handled
        }
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in
            guard !typing, !store.targets.isEmpty else { return .ignored }
            if store.list == .trash { return .ignored }
            store.trash(store.targets)
            return .handled
        }
        .onKeyPress(.escape) {
            guard !typing else { return .ignored }
            store.selection = []
            return .handled
        }
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            if !typing { store.selectAll() }
        }
    }

    /// Whether a card has the keyboard.
    private var typing: Bool { store.editing != nil || store.draft != nil || store.quickFindShown }

    private func placedInSections(_ draft: Draft, _ sections: [ListSection]) -> Bool {
        guard let after = draft.after else { return false }
        return sections.contains { $0.rows.contains { $0.object == after } }
    }
}

private struct SectionView: View {
    @Environment(Store.self) private var store
    let section: ListSection
    let list: ListID
    let first: Bool

    var body: some View {
        if section.header != .none {
            SectionHeader(header: section.header)
                .padding(.top, first ? 4 : 26)
                .padding(.bottom, 4)
        }
        ForEach(section.rows, id: \.object) { row in
            if store.editing == row.object {
                TodoEditor(row: row).id(row.object)
            } else {
                TodoRow(row: row, list: list)
            }
            if let draft = store.draft, draft.after == row.object {
                TodoEditor(draft: draft).id(draft.id)
            }
        }
    }
}

private struct SectionHeader: View {
    let header: ListSection.Header

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            switch header {
            case .none:
                EmptyView()
            case .evening:
                Label("This Evening", systemImage: "moon.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.evening)
            case .day(let number, let label):
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(number)").font(.system(size: 22, weight: .bold))
                    Text(label).font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                }
            case .title(let title):
                Text(title).font(.system(size: 14, weight: .semibold))
            case .group(let title, let shared):
                Label(title, systemImage: shared ? "person.2.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .labelStyle(GroupLabelStyle(shared: shared))
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .padding(.horizontal, 8)
    }
}

private struct GroupLabelStyle: LabelStyle {
    let shared: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
                .font(.system(size: shared ? 11 : 12, weight: .semibold))
                .foregroundStyle(shared ? Theme.shared : Theme.checked)
            configuration.title
        }
    }
}

private struct ListHeader: View {
    @Environment(Store.self) private var store
    let list: ListID

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 11) {
                Image(systemName: list.icon)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(list.color)
                Text(store.title(of: list))
                    .font(.system(size: 26, weight: .bold))
                Spacer()
                if list == .trash, !store.rows(of: .trash).isEmpty {
                    Button("Empty Trash") { store.confirmEmptyTrash = true }
                        .controlSize(.small)
                }
            }
            if case .space(let space) = list {
                let readOnly = store.info(space)?.readOnly ?? false
                Text(readOnly
                     ? "You no longer have access to this list. What was synced is kept, but can't be changed."
                     : "Shared with your group. Everyone in it sees these to-dos; your Today and When stay yours.")
                    .font(.system(size: 12))
                    .foregroundStyle(readOnly ? Theme.deadline : .secondary)
                    .padding(.leading, 2)
            }
        }
        .padding(.horizontal, 8)
    }
}

private struct EmptyList: View {
    let list: ListID

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: list.icon)
                .font(.system(size: 64, weight: .regular))
                .foregroundStyle(list.color.opacity(0.18))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.tertiary)
        }
        .allowsHitTesting(false)
    }

    private var message: String {
        switch list {
        case .inbox: "Nothing to sort through"
        case .today: "Nothing planned for today"
        case .upcoming: "Nothing scheduled"
        case .anytime: "Nothing to do, anytime"
        case .someday: "No somedays yet"
        case .logbook: "Nothing completed yet"
        case .trash: "The Trash is empty"
        case .space: "Nothing in this list yet"
        }
    }
}

/// New To-Do, When and Quick Find, along the bottom.
private struct BottomBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        let canAdd = store.list.newTodoWhen != nil && !store.isReadOnly(store.list)
        let personal = store.targets.allSatisfy { $0.space == (try? store.device.personalSpace()) }

        HStack(spacing: 34) {
            BarButton(icon: "plus", help: "New To-Do (⌘N)") { store.newTodo() }
                .disabled(!canAdd)
            BarButton(icon: "calendar", help: "When (⌘S)") { store.whenPickerShown = true }
                .disabled(store.targets.isEmpty || store.list == .trash)
                .popover(isPresented: Binding(
                    get: { store.whenPickerShown && store.editing == nil },
                    set: { store.whenPickerShown = $0 }
                ), arrowEdge: .top) {
                    WhenPicker(personal: personal) { when in
                        store.whenPickerShown = false
                        store.scheduleTargets(when)
                    }
                }
            BarButton(icon: "magnifyingglass", help: "Quick Find (⌘F)") { store.quickFindShown = true }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 38)
        .background(Theme.content)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

private struct BarButton: View {
    let icon: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 24)
                .background(RoundedRectangle(cornerRadius: 5).fill(hovering ? Color.primary.opacity(0.07) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .onHover { hovering = $0 }
        .help(help)
    }
}

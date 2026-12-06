import Attodo
import SwiftUI

/// The box to tick: square for a to-do, round for a project.
struct Checkbox: View {
    let state: String
    var project = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                shape(stroke: true)
                switch state {
                case "completed":
                    shape(stroke: false).foregroundStyle(Theme.checked)
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(.white)
                case "canceled":
                    shape(stroke: false).foregroundStyle(Theme.checkbox)
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .heavy))
                        .foregroundStyle(.white)
                default:
                    if hovering {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(Theme.checkbox)
                    }
                }
            }
            .frame(width: 14, height: 14)
            .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(state == "open" ? "Complete" : "Reopen")
    }

    @ViewBuilder
    private func shape(stroke: Bool) -> some View {
        if project {
            if stroke { Circle().strokeBorder(Theme.checked.opacity(0.9), lineWidth: 1.5) } else { Circle() }
        } else {
            if stroke {
                RoundedRectangle(cornerRadius: 3.5).strokeBorder(Theme.checkbox, lineWidth: 1.2)
            } else {
                RoundedRectangle(cornerRadius: 3.5)
            }
        }
    }
}

/// One to-do in a list.
struct TodoRow: View {
    @Environment(Store.self) private var store
    let row: Row
    let list: ListID

    private var selected: Bool { store.selection.contains(row.object) }
    private var inToday: Bool {
        guard row.isOpen, let date = row.date else { return false }
        return date <= store.today
    }

    /// What dragging or a context menu acts on: the selection, if this row is in it.
    private var refs: [ObjectRef] {
        selected ? store.ordered(list).map(\.object).filter(store.selection.contains) : [row.object]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Checkbox(state: row.state, project: row.object.isProject) {
                store.toggle([row.object])
            }
            .padding(.top, 2.5)
            .disabled(row.trashed || store.isReadOnly(list))

            if list == .logbook, let date = row.date {
                Text(LocalDay.short(date))
                    .font(Theme.metaFont.weight(.medium))
                    .foregroundStyle(Theme.checked)
                    .frame(width: 44, alignment: .leading)
                    .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    if list.marksToday && inToday {
                        Image(systemName: row.evening ? "moon.fill" : "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(row.evening ? Theme.evening : Theme.today)
                    }
                    Text(row.title.isEmpty ? "New To-Do" : row.title)
                        .font(row.object.isProject ? Theme.rowFont.weight(.semibold) : Theme.rowFont)
                        .foregroundStyle(row.isOpen && !row.trashed && !row.title.isEmpty ? .primary : .secondary)
                        .lineLimit(1)
                    if let notes = row.notes, !notes.isEmpty {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                if list.showsListOfRow, let context = row.project ?? row.spaceTitle {
                    Text(context)
                        .font(Theme.metaFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if let deadline = row.deadline, row.isOpen {
                let due = LocalDay.deadline(deadline, today: store.today)
                Label(due.text, systemImage: "flag.fill")
                    .font(Theme.metaFont)
                    .foregroundStyle(due.due ? Theme.deadline : .secondary)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Theme.selection : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.open(row.object) }
        .simultaneousGesture(TapGesture().onEnded { store.click(row.object) })
        .draggable(DragPayload.encode(refs)) {
            DragPreview(title: row.title, count: refs.count)
        }
        .contextMenu { RowMenu(refs: refs, list: list) }
        .id(row.object)
    }
}

struct DragPreview: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3.5).strokeBorder(Theme.checkbox, lineWidth: 1.2).frame(width: 14, height: 14)
            Text(count > 1 ? "\(count) to-dos" : title).font(Theme.rowFont)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 7))
    }
}

/// What a right-click on rows offers.
struct RowMenu: View {
    @Environment(Store.self) private var store
    let refs: [ObjectRef]
    let list: ListID

    var body: some View {
        if list == .trash {
            Button("Put Back") { store.putBack(refs) }
            Button("Delete Forever") { store.deleteForever(refs) }
        } else {
            let open = refs.contains { store.row($0)?.isOpen == true }
            Button(open ? "Complete" : "Reopen") { store.toggle(refs) }
            if refs.count == 1, let ref = refs.first {
                Button("Open") { store.open(ref) }
            }
            Menu("When") {
                ForEach(WhenPicker.options(personal: allPersonal), id: \.self) { when in
                    Button(when.title) { store.schedule(refs, when) }
                }
            }
            Divider()
            Button("Move to Trash") { store.trash(refs) }
        }
    }

    private var allPersonal: Bool {
        let personal = try? store.device.personalSpace()
        return refs.allSatisfy { $0.space == personal }
    }
}

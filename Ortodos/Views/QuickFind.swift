import Attodo
import SwiftUI

/// ⌘F: find a list or a to-do by typing, and go to it.
struct QuickFind: View {
    @Environment(Store.self) private var store
    @State private var highlighted = 0

    private var query: String { store.findQuery }
    @FocusState private var focused: Bool

    private enum Result: Identifiable {
        case list(ListID, String)
        case todo(Row, ListID)

        var id: String {
            switch self {
            case .list(let list, _): "l:\(list)"
            case .todo(let row, _): "t:\(row.object.space)/\(row.object.id)"
            }
        }
    }

    private var results: [Result] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let lists: [(ListID, String)] = ListID.fixed.map { ($0, $0.title) }
            + store.sharedSpaces.map { (.space($0.space), $0.title) }
        let listHits = lists.filter { $0.1.localizedCaseInsensitiveContains(q) }.map { Result.list($0.0, $0.1) }
        let todoHits = store.search(q).prefix(14).map { Result.todo($0.row, $0.list) }
        return listHits + todoHits
    }

    var body: some View {
        let results = results
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Quick Find", text: Binding(get: { store.findQuery }, set: { store.findQuery = $0 }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 18))
                    .focused($focused)
                    .onSubmit { choose(results) }
                    .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                        guard !results.isEmpty else { return .ignored }
                        let step = press.key == .upArrow ? -1 : 1
                        highlighted = max(0, min(results.count - 1, highlighted + step))
                        return .handled
                    }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            if !results.isEmpty {
                Divider()
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                            ResultRow(result: result, highlighted: index == highlighted)
                                .onTapGesture {
                                    highlighted = index
                                    choose(results)
                                }
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 340)
            } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                Divider()
                Text("No results")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(14)
            }
        }
        .frame(width: 500)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
        .onAppear { focused = true }
        .onChange(of: query) { highlighted = 0 }
        .onExitCommand { store.quickFindShown = false }
    }

    private func choose(_ results: [Result]) {
        guard results.indices.contains(highlighted) else { return }
        store.quickFindShown = false
        switch results[highlighted] {
        case .list(let list, _):
            store.go(to: list)
        case .todo(let row, let list):
            store.go(to: list, selecting: row.object)
        }
    }

    private struct ResultRow: View {
        let result: Result
        let highlighted: Bool

        var body: some View {
            HStack(spacing: 10) {
                switch result {
                case .list(let list, let title):
                    Image(systemName: list.icon)
                        .foregroundStyle(highlighted ? .white : list.color)
                        .frame(width: 18)
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Spacer()
                case .todo(let row, let list):
                    Image(systemName: row.isOpen ? "square" : "checkmark.square.fill")
                        .foregroundStyle(highlighted ? .white : Theme.checkbox)
                        .frame(width: 18)
                    Text(row.title).font(.system(size: 13)).lineLimit(1)
                    Spacer()
                    Label(row.spaceTitle ?? list.title, systemImage: list.icon)
                        .font(.system(size: 11))
                        .foregroundStyle(highlighted ? .white.opacity(0.85) : .secondary)
                }
            }
            .foregroundStyle(highlighted ? .white : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(highlighted ? Theme.checked : .clear))
            .contentShape(Rectangle())
        }
    }
}

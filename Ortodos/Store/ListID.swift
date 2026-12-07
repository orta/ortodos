import Attodo
import Foundation

/// A list in the sidebar: one of the engine's lists (SPEC §6), or a shared
/// list's own list.
enum ListID: Hashable {
    case inbox, today, upcoming, anytime, someday, logbook, trash
    case space(String)

    static let fixed: [ListID] = [.inbox, .today, .upcoming, .anytime, .someday, .logbook, .trash]

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .anytime: "Anytime"
        case .someday: "Someday"
        case .logbook: "Logbook"
        case .trash: "Trash"
        case .space: "Shared List"
        }
    }

    /// Where a new to-do made in this list goes, if one can be made here.
    var newTodoWhen: When? {
        switch self {
        case .inbox: .inbox
        case .today: .today
        case .upcoming: .tomorrow
        case .anytime, .space: .anytime
        case .someday: .someday
        case .logbook, .trash: nil
        }
    }

    /// The list's rows say which list they're in, unless the list is grouped by it.
    var showsListOfRow: Bool {
        switch self {
        case .today, .upcoming, .logbook, .trash, .inbox: true
        case .anytime, .someday, .space: false
        }
    }

    /// A to-do that is also in Today gets a star here.
    var marksToday: Bool {
        switch self {
        case .anytime, .someday, .space, .inbox: true
        case .today, .upcoming, .logbook, .trash: false
        }
    }
}

extension ObjectRef {
    var isProject: Bool { collection == "at.todos.project" }
}

/// A run of rows under one heading.
struct ListSection: Identifiable {
    enum Header: Hashable {
        case none
        case evening
        /// One day in Upcoming: its day of the month and a name for it.
        case day(number: Int, label: String)
        case title(String)
        case group(String, shared: Bool)
    }

    var id: String
    var header: Header
    var rows: [Row]
}

/// Splits a list's rows into sections: This Evening, Upcoming's days, the
/// Logbook's dates, and projects and shared lists by name.
func sections(of list: ListID, rows: [Row], today: String) -> [ListSection] {
    switch list {
    case .today:
        let day = rows.filter { !$0.evening }
        let evening = rows.filter(\.evening)
        var out = [ListSection(id: "today", header: .none, rows: day)]
        if !evening.isEmpty { out.append(ListSection(id: "evening", header: .evening, rows: evening)) }
        return out

    case .upcoming:
        return grouped(rows) { row in
            guard let date = row.date else { return ("later", .title("Later")) }
            return LocalDay.upcomingGroup(date, today: today)
        }

    case .logbook:
        return grouped(rows) { row in
            guard let date = row.date else { return ("earlier", .title("Earlier")) }
            return LocalDay.logbookGroup(date, today: today)
        }

    case .anytime, .someday:
        // Loose to-dos first, then each project or shared list under its name.
        let loose = rows.filter { $0.project == nil && $0.spaceTitle == nil }
        var out: [ListSection] = loose.isEmpty ? [] : [ListSection(id: "loose", header: .none, rows: loose)]
        out += grouped(rows.filter { $0.project != nil || $0.spaceTitle != nil }) { row in
            if let project = row.project { return ("p:" + project, .group(project, shared: false)) }
            let space = row.spaceTitle ?? ""
            return ("s:" + space, .group(space, shared: true))
        }
        return out.isEmpty ? [ListSection(id: "loose", header: .none, rows: [])] : out

    case .space:
        let loose = rows.filter { $0.project == nil }
        var out = [ListSection(id: "loose", header: .none, rows: loose)]
        out += grouped(rows.filter { $0.project != nil }) { row in
            ("p:" + row.project!, .group(row.project!, shared: false))
        }
        return out

    case .inbox, .trash:
        return [ListSection(id: "all", header: .none, rows: rows)]
    }
}

/// Groups rows in their order, keeping the groups in the order they first appear.
private func grouped(_ rows: [Row], by key: (Row) -> (String, ListSection.Header)) -> [ListSection] {
    var out: [ListSection] = []
    var index: [String: Int] = [:]
    for row in rows {
        let (id, header) = key(row)
        if let i = index[id] {
            out[i].rows.append(row)
        } else {
            index[id] = out.count
            out.append(ListSection(id: id, header: header, rows: [row]))
        }
    }
    return out
}

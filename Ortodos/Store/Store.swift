import AppKit
import Attodo
import Foundation
import Observation
import SwiftUI

/// A to-do being written that the engine doesn't have yet. It becomes one
/// when it's closed with a title.
struct Draft: Equatable {
    var list: ListID
    var space: String
    var when: When
    /// It's shown below this row, or at the end of the list.
    var after: ObjectRef?
    var title = ""
    var notes = ""
    let id = UUID()
}

/// The app's state: the engine's lists as rows, what's selected and open,
/// and the sync loop. One per app; the window and the menus share it.
@MainActor @Observable
final class Store {
    let backend: Backend
    var device: Device { backend.device }

    // MARK: What the lists show

    /// The user's local date, as the lists were last read.
    private(set) var today = localDate()
    /// Each list's rows, in the engine's order, with recently completed rows still in place.
    private(set) var rows: [ListID: [Row]] = [:]
    private(set) var spaces: [SpaceInfo] = []
    /// Records with changes that haven't reached a host.
    private(set) var pending = 0

    // MARK: The window

    var list: ListID = .today {
        didSet {
            guard oldValue != list else { return }
            selection = []
            anchor = nil
            editing = nil
            commitDraft(select: false)
            lingering.removeAll()
            refresh()
        }
    }
    var selection: Set<ObjectRef> = []
    /// Where a shift-click or shift-arrow extends the selection from.
    var anchor: ObjectRef?
    /// The to-do that's open as a card.
    var editing: ObjectRef?
    var draft: Draft?
    var whenPickerShown = false
    var quickFindShown = false {
        didSet { if !quickFindShown { findQuery = "" } }
    }
    var findQuery = ""
    var confirmEmptyTrash = false
    /// The window's undo manager, set by the window.
    var undo: UndoManager?

    // MARK: Syncing

    private(set) var isSyncing = false
    private(set) var lastSynced: Date?
    /// The last problem with each space, by its ref, and with finding the
    /// account's spaces, as `"spaces"`.
    private(set) var problems: [String: String] = [:]
    /// The sync status popover, from clicking the sidebar's footer.
    var syncStatusShown = false

    /// The problems, labelled by where they happened: finding the lists
    /// first, then each list.
    var labelledProblems: [(place: String, message: String)] {
        problems
            .map { key, message in
                let place = key == "spaces" ? "Finding your lists"
                    : info(key)?.kind == .personal ? "Your to-dos"
                    : title(of: .space(key))
                return (key == "spaces" ? 0 : 1, place, message)
            }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
            .map { ($0.1, $0.2) }
    }
    /// The last edit the engine refused, for an alert.
    var refused: String?

    private struct Linger {
        var list: ListID
        var index: Int
        var until: Date
    }

    /// Rows toggled a moment ago, kept where they were for a beat so the
    /// checkmark can be seen before the row moves on.
    private var lingering: [ObjectRef: Linger] = [:]
    private var round: Task<Void, Never>?
    private var again = false
    private var flush: Task<Void, Never>?
    private var background: [Task<Void, Never>] = []
    /// Syncing stopped: the account's session ended.
    private var paused = false
    /// When to look for the account's spaces again.
    private var discoverAfter = Date.distantPast

    init(backend: Backend) {
        self.backend = backend
        refresh()
        start()
    }

    // MARK: - Reading

    func rows(of list: ListID) -> [Row] { rows[list] ?? [] }

    func sections(of list: ListID) -> [ListSection] {
        Ortodos.sections(of: list, rows: rows(of: list), today: today)
    }

    /// The rows in the order they're shown, for moving through them.
    func ordered(_ list: ListID) -> [Row] { sections(of: list).flatMap(\.rows) }

    var inboxCount: Int { rows(of: .inbox).filter(\.isOpen).count }
    var todayCount: Int { rows(of: .today).filter(\.isOpen).count }
    /// To-dos in Today whose deadline is today or past.
    var dueCount: Int {
        rows(of: .today).filter { row in
            row.isOpen && row.deadline.map { LocalDay.deadline($0, today: today).due } == true
        }.count
    }

    var sharedSpaces: [SpaceInfo] { spaces.filter { $0.kind == .shared } }

    func info(_ space: String) -> SpaceInfo? { spaces.first { $0.space == space } }

    func title(of list: ListID) -> String {
        if case .space(let space) = list { return info(space)?.title ?? "Shared List" }
        return list.title
    }

    func isReadOnly(_ list: ListID) -> Bool {
        if case .space(let space) = list { return info(space)?.readOnly ?? false }
        return false
    }

    func row(_ ref: ObjectRef) -> Row? {
        if let row = rows(of: list).first(where: { $0.object == ref }) { return row }
        for rows in rows.values { if let row = rows.first(where: { $0.object == ref }) { return row } }
        return nil
    }

    /// What the menus and shortcuts act on: the open card, or else the selection, in order.
    var targets: [ObjectRef] {
        if let editing { return [editing] }
        return ordered(list).map(\.object).filter(selection.contains)
    }

    /// The list a to-do is best seen in, for Quick Find.
    func home(of ref: ObjectRef) -> ListID? {
        let order: [ListID] = [.today, .inbox, .upcoming, .anytime, .someday]
            + sharedSpaces.map { .space($0.space) } + [.logbook, .trash]
        return order.first { rows(of: $0).contains { $0.object == ref } }
    }

    /// Every to-do whose title or notes contain `query`, with its list.
    func search(_ query: String) -> [(row: Row, list: ListID)] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var seen = Set<ObjectRef>()
        var out: [(Row, ListID)] = []
        let order: [ListID] = [.today, .inbox, .upcoming, .anytime, .someday]
            + sharedSpaces.map { .space($0.space) } + [.logbook]
        for list in order {
            for row in rows(of: list) where !seen.contains(row.object) {
                if row.title.localizedCaseInsensitiveContains(q) || (row.notes?.localizedCaseInsensitiveContains(q) ?? false) {
                    seen.insert(row.object)
                    out.append((row, list))
                }
            }
        }
        return out
    }

    /// Reads every list again from the device.
    func refresh() {
        today = localDate()
        do {
            let lists = try device.lists(today: today)
            var fresh: [ListID: [Row]] = [
                .inbox: try device.rows(lists.inbox, today: today),
                .today: try device.rows(lists.today, today: today),
                .upcoming: try device.rows(lists.upcoming, today: today),
                .anytime: try device.rows(lists.anytime, today: today),
                .someday: try device.rows(lists.someday, today: today),
                .logbook: try device.rows(lists.logbook, today: today),
                .trash: try device.rows(lists.trash, today: today),
            ]
            spaces = try device.spaces()
            for info in spaces where info.kind == .shared {
                fresh[.space(info.space)] = try device.rows(device.spaceList(info.space), today: today)
            }
            pending = try device.pending()

            let now = Date()
            lingering = lingering.filter { $0.value.until > now }
            for (ref, linger) in lingering.sorted(by: { $0.value.index < $1.value.index }) {
                guard var rows = fresh[linger.list], !rows.contains(where: { $0.object == ref }),
                      let row = try device.rows([Listed(object: ref)], today: today).first
                else { continue }
                rows.insert(row, at: min(linger.index, rows.count))
                fresh[linger.list] = rows
            }
            rows = fresh
        } catch {
            refused = Self.describe(error)
        }

        if case .space(let space) = list, info(space) == nil {
            list = .today
        }
        let shown = Set(rows(of: list).map(\.object))
        if !selection.isSubset(of: shown) { selection.formIntersection(shown) }
        if let editing, !shown.contains(editing) { self.editing = nil }
    }

    // MARK: - Selecting

    func click(_ ref: ObjectRef) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if selection.contains(ref) { selection.remove(ref) } else { selection.insert(ref) }
            anchor = ref
        } else if flags.contains(.shift), let anchor {
            selectRange(from: anchor, to: ref)
        } else {
            selection = [ref]
            anchor = ref
        }
        if editing != nil && editing != ref { editing = nil }
        commitDraft(select: false)
    }

    private func selectRange(from: ObjectRef, to: ObjectRef) {
        let order = ordered(list).map(\.object)
        guard let a = order.firstIndex(of: from), let b = order.firstIndex(of: to) else {
            selection = [to]
            return
        }
        selection = Set(order[min(a, b)...max(a, b)])
    }

    /// Up or down a row, from the last one selected; `extend` keeps the others.
    func move(_ step: Int, extend: Bool = false) {
        let order = ordered(list).map(\.object)
        guard !order.isEmpty else { return }
        let current = targets.isEmpty ? nil : (step > 0 ? targets.last : targets.first)
        let next: ObjectRef
        if let current, let i = order.firstIndex(of: current) {
            next = order[max(0, min(order.count - 1, i + step))]
        } else {
            next = step > 0 ? order.first! : order.last!
        }
        if extend, let anchor {
            selectRange(from: anchor, to: next)
            selection.insert(next)
        } else {
            selection = [next]
            anchor = next
        }
        editing = nil
    }

    func selectAll() {
        selection = Set(rows(of: list).map(\.object))
    }

    func open(_ ref: ObjectRef) {
        guard !isTrashed(ref) else { return }
        commitDraft(select: false)
        selection = [ref]
        anchor = ref
        editing = ref
    }

    func openSelection() {
        if let first = targets.first { open(first) }
    }

    /// Closes the open card, making the draft a to-do if it has a title.
    func close() {
        editing = nil
        commitDraft()
    }

    func go(to list: ListID, selecting ref: ObjectRef? = nil) {
        self.list = list
        if let ref {
            selection = [ref]
            anchor = ref
        }
    }

    private func isTrashed(_ ref: ObjectRef) -> Bool {
        rows(of: .trash).contains { $0.object == ref }
    }

    /// Where the selection goes when the selected rows leave the list.
    private func selectionAfterRemoving(_ refs: [ObjectRef]) -> ObjectRef? {
        let order = ordered(list).map(\.object)
        let gone = Set(refs)
        guard let last = order.lastIndex(where: gone.contains) else { return nil }
        return order[(last + 1)...].first { !gone.contains($0) }
            ?? order[..<last].last { !gone.contains($0) }
    }

    // MARK: - Editing

    /// Starts a new to-do in the current list, below the selection.
    func newTodo() {
        guard var when = list.newTodoWhen, !isReadOnly(list) else { return }
        commitDraft(select: false)
        let space: String
        if case .space(let shared) = list {
            space = shared
        } else {
            guard let personal = try? device.personalSpace() else { return }
            space = personal
        }
        let after = targets.last
        if list == .today, let after, row(after)?.evening == true { when = .evening }
        editing = nil
        selection = []
        draft = Draft(list: list, space: space, when: when, after: after)
    }

    /// Makes the draft a to-do, if it has a title, and selects it.
    private func commitDraft(select: Bool = true) {
        guard let draft else { return }
        self.draft = nil
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var made: ObjectRef?
        apply {
            let ref = try device.addTodo(title, in: draft.space, when: draft.when, today: today)
            made = ref
            let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty { try device.setNotes(ref, to: notes) }
        }
        guard let made else { return }
        registerUndo("New To-Do") { $0.trash([made]) }
        if select {
            selection = [made]
            anchor = made
        }
        changed()
    }

    func setTitle(_ ref: ObjectRef, _ title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let old = row(ref)?.title, old != title, !title.isEmpty else { return }
        apply { try device.setTitle(ref, to: title) }
        registerUndo("Edit Title") { $0.setTitle(ref, old) }
        changed()
    }

    func setNotes(_ ref: ObjectRef, _ notes: String) {
        let old = row(ref)?.notes ?? ""
        guard old != notes else { return }
        apply { try device.setNotes(ref, to: notes) }
        registerUndo("Edit Notes") { $0.setNotes(ref, old) }
        changed()
    }

    /// Completes the open ones, or reopens them if all are done.
    func toggle(_ refs: [ObjectRef]) {
        guard !refs.isEmpty else { return }
        let shown = rows(of: list)
        let until = Date().addingTimeInterval(2.4)
        for ref in refs {
            if let i = shown.firstIndex(where: { $0.object == ref }) {
                lingering[ref] = Linger(list: list, index: i, until: until)
            }
        }
        apply { for ref in refs { try device.toggleDone(ref) } }
        let anyOpen = refs.contains { row($0)?.isOpen == true }
        registerUndo(anyOpen ? "Complete" : "Reopen") { $0.toggle(refs) }
        changed()
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.easeInOut(duration: 0.25)) { self.refresh() }
        }
    }

    func toggleTargets() {
        toggle(targets)
    }

    /// When to do them (SPEC §6.1). In a shared list this is the user's own plan.
    func schedule(_ refs: [ObjectRef], _ when: When) {
        guard !refs.isEmpty else { return }
        let previous = refs.map { ($0, self.when(of: $0)) }
        let next = selectionAfterRemoving(refs)
        apply { for ref in refs { try device.schedule(ref, when, today: today) } }
        let restorable = previous.compactMap { ref, when in when.map { (ref, $0) } }
        if !restorable.isEmpty {
            registerUndo("Change When") { store in
                for (ref, when) in restorable { store.schedule([ref], when) }
            }
        }
        changed()
        if !refs.contains(where: { r in rows(of: list).contains { $0.object == r } }) {
            selection = next.map { [$0] } ?? []
        }
    }

    func scheduleTargets(_ when: When) {
        schedule(targets, when)
    }

    /// When a to-do is now, as far as it can be put back.
    func when(of ref: ObjectRef) -> When? {
        func has(_ list: ListID) -> Row? { rows(of: list).first { $0.object == ref } }
        if has(.inbox) != nil { return .inbox }
        if let row = has(.today) { return row.evening ? .evening : .today }
        if let row = has(.upcoming) {
            return row.date == LocalDay.adding(1, to: today) ? .tomorrow : nil
        }
        if has(.someday) != nil { return .someday }
        if has(.anytime) != nil { return .anytime }
        return nil
    }

    func trash(_ refs: [ObjectRef]) {
        guard !refs.isEmpty else { return }
        let next = selectionAfterRemoving(refs)
        apply { for ref in refs { try device.trash(ref) } }
        registerUndo("Move to Trash") { $0.putBack(refs) }
        if let editing, refs.contains(editing) { self.editing = nil }
        changed()
        selection = next.map { [$0] } ?? []
    }

    func putBack(_ refs: [ObjectRef]) {
        guard !refs.isEmpty else { return }
        apply { for ref in refs { try device.trash(ref, false) } }
        registerUndo("Put Back") { $0.trash(refs) }
        changed()
    }

    /// Deletes for good: every app stops showing them. Can't be undone.
    func deleteForever(_ refs: [ObjectRef]) {
        guard !refs.isEmpty else { return }
        apply { for ref in refs { try device.deleteForever(ref) } }
        changed()
    }

    func emptyTrash() {
        deleteForever(rows(of: .trash).map(\.object))
    }

    /// Something dropped on a list in the sidebar.
    func drop(_ payloads: [String], on target: ListID) -> Bool {
        let refs = payloads.flatMap(DragPayload.decode)
        guard !refs.isEmpty else { return false }
        switch target {
        case .inbox:
            let personal = try? device.personalSpace()
            let mine = refs.filter { $0.space == personal }
            guard !mine.isEmpty else { return false }
            schedule(mine, .inbox)
        case .today: schedule(refs, .today)
        case .upcoming: schedule(refs, .tomorrow)
        case .anytime: schedule(refs, .anytime)
        case .someday: schedule(refs, .someday)
        case .logbook:
            let open = refs.filter { row($0)?.isOpen == true }
            guard !open.isEmpty else { return false }
            toggle(open)
        case .trash: trash(refs)
        case .space:
            // A to-do can't change lists yet: the engine has no move.
            return false
        }
        return true
    }

    private func apply(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            refused = Self.describe(error)
        }
    }

    /// After an edit: show it, save it, and send it in a moment.
    private func changed() {
        refresh()
        backend.save()
        flush?.cancel()
        guard backend.transport != nil else { return }
        flush = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { syncNow() }
        }
    }

    private func registerUndo(_ name: String, _ action: @escaping @MainActor (Store) -> Void) {
        guard let undo else { return }
        undo.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated { action(store) }
        }
        undo.setActionName(name)
    }

    static func describe(_ error: Error) -> String {
        guard let e = error as? AttodoError else { return error.localizedDescription }
        switch e.code {
        case "ReadOnly": return "You can no longer edit this list."
        case "Deleted", "NotFound": return "That to-do no longer exists."
        case "TooLarge": return "That's too long to save."
        case "UnknownSpace": return "This Mac doesn't sync that list."
        default: return e.message
        }
    }

    // MARK: - Syncing

    var canSync: Bool { backend.transport != nil && !paused }

    /// Stops syncing, for a session that has ended.
    func pauseSync() {
        paused = true
        round?.cancel()
    }

    /// Stops everything, for a store that's being replaced.
    func stop() {
        pauseSync()
        flush?.cancel()
        for task in background { task.cancel() }
        background = []
        backend.save()
    }

    /// Adds to-dos from elsewhere (this Mac, before signing in) to the
    /// personal space.
    func copyIn(_ todos: [(row: Row, when: When)]) {
        guard let personal = try? device.personalSpace() else { return }
        apply {
            for (row, when) in todos {
                let copy = try device.addTodo(row.title, in: personal, when: when, today: today)
                if let notes = row.notes, !notes.isEmpty { try device.setNotes(copy, to: notes) }
            }
        }
        changed()
    }

    /// One round: sync each space. A call during a round asks for one more after it.
    func syncNow() {
        guard canSync else { return }
        if round != nil {
            again = true
            return
        }
        round = Task {
            repeat {
                again = false
                await syncAll()
            } while again
            round = nil
        }
    }

    private func syncAll() async {
        guard let transport = backend.transport, !paused else { return }
        isSyncing = true
        // The account's spaces, now and then: new shared lists show up here.
        if let discover = backend.discover, Date() >= discoverAfter {
            do {
                for found in try await discover() { try device.addSpace(found.space, kind: found.kind) }
                discoverAfter = Date().addingTimeInterval(300)
                problems["spaces"] = nil
            } catch {
                // Offline, say: sync the spaces the device already knows.
                problems["spaces"] = AppModel.describe(error)
            }
        }
        for info in (try? device.spaces()) ?? [] {
            if paused || Task.isCancelled { break }
            do {
                let report = try await device.sync(info.space, over: transport)
                let found = report.pull.failed.map { "\($0.repo): \($0.error.message)" }
                    + report.flush.rejected.map { "Not saved: \($0.title ?? $0.path.rkey) (\($0.error))" }
                    + [report.flush.stopped?.message].compactMap { $0 }
                problems[info.space] = found.isEmpty ? nil : found.joined(separator: "\n")
            } catch {
                problems[info.space] = Self.describe(error)
            }
            withAnimation(.easeInOut(duration: 0.2)) { refresh() }
        }
        isSyncing = false
        lastSynced = Date()
        backend.save()
    }

    /// Syncs when the app comes to the front or goes to the back, every
    /// little while in between, and when the day changes.
    private func start() {
        let center = NotificationCenter.default
        background.append(Task { [weak self] in
            for await _ in center.notifications(named: NSApplication.didBecomeActiveNotification) {
                self?.syncNow()
            }
        })
        background.append(Task { [weak self] in
            for await _ in center.notifications(named: NSApplication.willResignActiveNotification) {
                self?.syncNow()
            }
        })
        background.append(Task { [weak self] in
            for await _ in center.notifications(named: .NSCalendarDayChanged) {
                self?.refresh()
            }
        })
        guard canSync else { return }
        let interval = backend.pollInterval
        // Hosts are polled only while the app is in front (SPEC §8.8). The
        // demo's network is in memory, so it keeps going, to show the friend.
        let always = backend.isDemo
        background.append(Task { [weak self] in
            self?.syncNow()
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                if always || NSApp.isActive { self?.syncNow() }
            }
        })
        if let friend = backend.friend {
            background.append(Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(.random(in: 15...30)))
                    await friend.act()
                }
            })
        }
    }
}

/// To-dos being dragged, as text: JSON of their references.
enum DragPayload {
    static let prefix = "ortodos-refs:"

    static func encode(_ refs: [ObjectRef]) -> String {
        let data = (try? JSONEncoder().encode(refs)) ?? Data()
        return prefix + String(decoding: data, as: UTF8.self)
    }

    static func decode(_ text: String) -> [ObjectRef] {
        guard text.hasPrefix(prefix) else { return [] }
        return (try? JSONDecoder().decode([ObjectRef].self, from: Data(text.dropFirst(prefix.count).utf8))) ?? []
    }
}

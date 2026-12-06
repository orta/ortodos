#if DEBUG
import AppKit
import Attodo
import Foundation

/// Launch arguments that open the app in a given state, for screenshots and
/// for checking a layout without clicking through to it. Debug builds only.
///
///     Ortodos.app/Contents/MacOS/Ortodos --demo -list upcoming -open 2
///
/// `-list` inbox | today | upcoming | anytime | someday | logbook | trash | a shared list's title
/// `-select n`, `-open n`, `-toggle n`: the nth row of the list
/// `-new YES`: a new to-do's card, `-type text` to fill in its title, `-close YES` to close it
/// `-when YES`: the When popover
/// `-find text`: Quick Find, searching for `text`
/// `-syncStatus YES`: the sync status popover
/// `-appearance dark` or `light`
enum DebugLaunch {
    static func apply(to store: Store) {
        let args = UserDefaults.standard
        switch args.string(forKey: "appearance") {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        if let name = args.string(forKey: "list")?.lowercased() {
            if let list = ListID.fixed.first(where: { $0.title.lowercased() == name }) {
                store.list = list
            } else if let shared = store.sharedSpaces.first(where: { $0.title.lowercased() == name }) {
                store.list = .space(shared.space)
            }
        }
        let rows = store.ordered(store.list)
        func nth(_ key: String) -> ObjectRef? {
            let n = args.integer(forKey: key)
            return rows.indices.contains(n - 1) ? rows[n - 1].object : nil
        }
        if let ref = nth("select") { store.selection = [ref] }
        if let ref = nth("toggle") { store.toggle([ref]) }
        if let ref = nth("open") { store.open(ref) }
        if args.bool(forKey: "new") { store.newTodo() }
        if let text = args.string(forKey: "type") { store.draft?.title = text }
        if args.bool(forKey: "close") { store.close() }
        if args.bool(forKey: "when") { store.whenPickerShown = true }
        if let query = args.string(forKey: "find") {
            store.findQuery = query
            store.quickFindShown = true
        }
        if args.bool(forKey: "syncStatus") { store.syncStatusShown = true }
    }
}
#endif

import AppKit
import Attodo
import SwiftUI

enum Theme {
    static let inbox = Color(red: 0.20, green: 0.53, blue: 0.96)
    static let today = Color(red: 0.98, green: 0.76, blue: 0.05)
    static let upcoming = Color(red: 0.92, green: 0.22, blue: 0.33)
    static let anytime = Color(red: 0.20, green: 0.64, blue: 0.64)
    static let someday = Color(red: 0.78, green: 0.64, blue: 0.42)
    static let logbook = Color(red: 0.30, green: 0.70, blue: 0.30)
    static let trash = Color(nsColor: .tertiaryLabelColor)
    static let evening = Color(red: 0.36, green: 0.50, blue: 0.86)
    static let shared = Color(red: 0.42, green: 0.45, blue: 0.95)
    static let deadline = Color(red: 0.90, green: 0.27, blue: 0.30)

    static let checkbox = Color(nsColor: .tertiaryLabelColor)
    static let checked = Color(red: 0.24, green: 0.52, blue: 0.97)
    static let selection = Color(nsColor: .selectedContentBackgroundColor).opacity(0.16)
    static let content = Color(nsColor: .textBackgroundColor)
    /// An open to-do's card: white on white with a shadow, and lifted a shade in the dark.
    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.19, alpha: 1)
            : NSColor.white
    })
    static let hairline = Color(nsColor: .separatorColor)

    static let rowFont = Font.system(size: 14)
    static let metaFont = Font.system(size: 11.5)
}

extension ListID {
    var icon: String {
        switch self {
        case .inbox: "tray.fill"
        case .today: "star.fill"
        case .upcoming: "calendar"
        case .anytime: "square.stack.3d.up.fill"
        case .someday: "archivebox.fill"
        case .logbook: "checkmark.square.fill"
        case .trash: "trash"
        case .space: "person.2.fill"
        }
    }

    var color: Color {
        switch self {
        case .inbox: Theme.inbox
        case .today: Theme.today
        case .upcoming: Theme.upcoming
        case .anytime: Theme.anytime
        case .someday: Theme.someday
        case .logbook: Theme.logbook
        case .trash: Theme.trash
        case .space: Theme.shared
        }
    }
}

extension When {
    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .evening: "This Evening"
        case .tomorrow: "Tomorrow"
        case .anytime: "Anytime"
        case .someday: "Someday"
        }
    }

    var icon: String {
        switch self {
        case .inbox: "tray.fill"
        case .today: "star.fill"
        case .evening: "moon.fill"
        case .tomorrow: "calendar"
        case .anytime: "square.stack.3d.up.fill"
        case .someday: "archivebox.fill"
        }
    }

    var color: Color {
        switch self {
        case .inbox: Theme.inbox
        case .today: Theme.today
        case .evening: Theme.evening
        case .tomorrow: Theme.upcoming
        case .anytime: Theme.anytime
        case .someday: Theme.someday
        }
    }

    /// The key that schedules it, with ⌘, as Things has it.
    var shortcut: KeyEquivalent? {
        switch self {
        case .today: "t"
        case .evening: "e"
        case .anytime: "r"
        case .someday: "o"
        case .inbox, .tomorrow: nil
        }
    }
}

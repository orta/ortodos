import Attodo
import Foundation

/// The to-dos a new device starts with.
enum Welcome {
    /// First run, on this Mac: a short tour, in to-dos.
    static func seed(_ device: Device, in personal: String) throws {
        let today = localDate()
        let hello = try device.addTodo("Welcome to Ortodos", in: personal, when: .today, today: today)
        try device.setNotes(hello, to: """
            Ortodos keeps your to-dos with attodo, an open format on atproto, so other attodo apps can read and write them too.

            Double-click a to-do to open it. Press Return to close it again.
            """)
        let keys = try device.addTodo("Learn the shortcuts", in: personal, when: .today, today: today)
        try device.setNotes(keys, to: """
            ⌘N or Space: a new to-do
            ⌘K: complete
            ⌘T, ⌘E, ⌘R, ⌘O: Today, This Evening, Anytime, Someday
            ⌘S: When…
            ⌘⌫: move to the Trash
            ⌘1 to ⌘6: go to a list
            ⌘F: Quick Find
            """)
        try device.addTodo("Drag a to-do onto Someday in the sidebar", in: personal, when: .inbox, today: today)
        try device.addTodo("Complete this one with ⌘K", in: personal, when: .inbox, today: today)
    }

    /// The demo: enough in every list to see how each one looks.
    static func seedDemo(_ device: Device, in personal: String, shared: [String]) throws {
        let today = localDate()
        func add(_ title: String, _ when: When, notes: String? = nil) throws -> ObjectRef {
            let ref = try device.addTodo(title, in: personal, when: when, today: today)
            if let notes { try device.setNotes(ref, to: notes) }
            return ref
        }
        _ = try add("Read the attodo spec", .inbox, notes: "SPEC.md in todos.at: spaces, merging and the lists.")
        _ = try add("Reply to Jun about the offsite", .inbox)
        _ = try add("Book the dentist", .today)
        _ = try add("Review the quarterly plan", .today, notes: "Focus on the hiring section.")
        _ = try add("Call Mum", .evening)
        _ = try add("Water the plants", .evening)
        _ = try add("Pick up the dry cleaning", .tomorrow)
        _ = try add("Plan a weekend hike", .anytime)
        _ = try add("Fix the bike's back tyre", .anytime)
        _ = try add("Learn to make sourdough", .someday)
        _ = try add("Visit Lisbon", .someday)
        let done = try add("Set up attodo", .today)
        try device.toggleDone(done)

        // Something from the shared lists in your own Today: only you see it there.
        if let groceries = shared.first,
           let milk = try device.rows(device.spaceList(groceries), today: today).first {
            try device.schedule(milk.object, .today, today: today)
        }
    }
}

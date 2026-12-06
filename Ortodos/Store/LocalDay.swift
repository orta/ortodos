import Foundation

/// The engine's dates are local days, `YYYY-MM-DD` in the Gregorian calendar.
/// These turn them into what the lists show.
enum LocalDay {
    private static let gregorian: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// The day at noon UTC, so that day arithmetic never meets a DST change.
    static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// Days from `from` to `to`: 1 when `to` is tomorrow.
    static func days(from: String, to: String) -> Int? {
        guard let a = date(from), let b = date(to) else { return nil }
        return gregorian.dateComponents([.day], from: a, to: b).day
    }

    static func adding(_ days: Int, to day: String) -> String? {
        guard let d = date(day), let moved = gregorian.date(byAdding: .day, value: days, to: d) else { return nil }
        let c = gregorian.dateComponents([.year, .month, .day], from: moved)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private static func format(_ day: String, _ template: String) -> String {
        guard let d = date(day) else { return day }
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }

    static func weekday(_ day: String) -> String { format(day, "EEEE") }
    static func short(_ day: String) -> String { format(day, "MMMd") }
    static func month(_ day: String) -> String { format(day, "MMMM") }
    static func monthYear(_ day: String) -> String { format(day, "MMMMyyyy") }

    static func dayNumber(_ day: String) -> Int {
        guard let d = date(day) else { return 0 }
        return gregorian.component(.day, from: d)
    }

    private static func sameMonth(_ a: String, _ b: String) -> Bool { a.prefix(7) == b.prefix(7) }
    private static func sameYear(_ a: String, _ b: String) -> Bool { a.prefix(4) == b.prefix(4) }

    /// Upcoming's headings: each of the next seven days, then the rest of
    /// this month, then each month.
    static func upcomingGroup(_ day: String, today: String) -> (String, ListSection.Header) {
        let n = days(from: today, to: day) ?? 0
        if n <= 7 {
            let label = n <= 0 ? "Today" : n == 1 ? "Tomorrow" : weekday(day)
            return ("d:" + day, .day(number: dayNumber(day), label: label))
        }
        if sameMonth(day, today) {
            return ("m:" + day.prefix(7), .title("Rest of \(month(day))"))
        }
        return ("m:" + day.prefix(7), .title(sameYear(day, today) ? month(day) : monthYear(day)))
    }

    /// The Logbook's headings: today, yesterday, then each month.
    static func logbookGroup(_ day: String, today: String) -> (String, ListSection.Header) {
        let n = days(from: day, to: today) ?? 0
        if n <= 0 { return ("today", .title("Today")) }
        if n == 1 { return ("yesterday", .title("Yesterday")) }
        return ("m:" + day.prefix(7), .title(sameYear(day, today) ? month(day) : monthYear(day)))
    }

    /// A deadline as a row shows it, and whether it's due.
    static func deadline(_ day: String, today: String) -> (text: String, due: Bool) {
        let n = days(from: today, to: day) ?? 0
        switch n {
        case ..<(-1): return ("\(-n) days ago", true)
        case -1: return ("yesterday", true)
        case 0: return ("today", true)
        case 1: return ("tomorrow", false)
        case 2...7: return ("\(n) days left", false)
        default: return (short(day), false)
        }
    }
}

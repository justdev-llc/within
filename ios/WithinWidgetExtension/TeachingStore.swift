import Foundation

struct Teaching: Codable, Hashable, Identifiable {
    let id: String
    let tradition: String
    let scripture: String
    let reference: String
    let text: String
    let shortText: String
    let contentType: String
    let language: String
    let attribution: String?
}

private struct TeachingLibrary: Codable {
    let tradition: String
    let version: Int
    let teachings: [Teaching]
}

/// Native mirror of `lib/services/teaching_service.dart`. The selection rule
/// must stay identical so the app and widgets always show the same teaching.
/// With k traditions chosen, each sorted by id, in the app's order:
///
///   dayNumber = whole days from 2025-01-01 to the local calendar date
///   library   = libraries[dayNumber mod k]          (they take turns daily)
///   index     = floor(dayNumber / k) mod library.count
struct TeachingStore {
    let libraries: [[Teaching]]

    init(teachings: [Teaching]) {
        self.init(libraries: [teachings])
    }

    init(libraries: [[Teaching]]) {
        self.libraries = libraries.map { $0.sorted { $0.id < $1.id } }
    }

    /// The app's order for traditions; must match the `Tradition` enum.
    static let traditionOrder = ["buddhism", "christianity", "hinduism", "islam"]

    /// Loads the JSON copied into the extension bundle from `assets/teachings/`.
    static func load(tradition: String = "buddhism", bundle: Bundle = .main) -> TeachingStore? {
        load(traditions: [tradition], bundle: bundle)
    }

    /// Loads and mixes several traditions, e.g. as saved: "buddhism,islam".
    /// Unknown ids are skipped; nil if none load.
    static func load(traditions: [String], bundle: Bundle = .main) -> TeachingStore? {
        let wanted = Set(traditions.map { $0.trimmingCharacters(in: .whitespaces) })
        let libraries = traditionOrder.filter(wanted.contains).compactMap { id -> [Teaching]? in
            guard
                let url = bundle.url(forResource: id, withExtension: "json"),
                let data = try? Data(contentsOf: url),
                let library = try? JSONDecoder().decode(TeachingLibrary.self, from: data),
                !library.teachings.isEmpty
            else { return nil }
            return library.teachings
        }
        return libraries.isEmpty ? nil : TeachingStore(libraries: libraries)
    }

    /// The user's local calendar, forced to Gregorian so the date components
    /// match Dart's `DateTime` even when the device uses e.g. the Buddhist calendar.
    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static let epoch = utcCalendar.date(from: DateComponents(year: 2025, month: 1, day: 1))!

    /// Whole calendar days between 2025-01-01 and `date`'s local Y/M/D. Only the
    /// date components are used, re-anchored in UTC, so DST can't shift the result.
    static func dayNumber(for date: Date, calendar: Calendar = localCalendar) -> Int {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let day = utcCalendar.date(from: components)!
        return utcCalendar.dateComponents([.day], from: epoch, to: day).day!
    }

    func teaching(for date: Date, calendar: Calendar = localCalendar) -> Teaching {
        let day = Self.dayNumber(for: date, calendar: calendar)
        let count = libraries.count
        // Swift's % keeps the sign, so normalise for dates before the epoch;
        // subtracting the remainder first makes the division round down.
        let turn = ((day % count) + count) % count
        let library = libraries[turn]
        let round = (day - turn) / count
        return library[((round % library.count) + library.count) % library.count]
    }
}

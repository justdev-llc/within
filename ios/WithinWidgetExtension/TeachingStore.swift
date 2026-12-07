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

/// The person's own quotes, as the app saves them (`MyQuotes.encode` in
/// `lib/models/my_quote.dart`), and the one they've pinned, if any.
struct MyQuotes: Decodable {
    struct Quote: Decodable {
        let id: String
        let text: String
        let author: String?
    }

    let quotes: [Quote]
    let pinned: String?

    static func decode(_ saved: String?) -> MyQuotes? {
        guard let data = saved?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(MyQuotes.self, from: data)
    }

    /// Must match `MyQuote.toTeaching` in the app.
    static func teaching(_ quote: Quote, pinned: Bool = false) -> Teaching {
        Teaching(
            id: quote.id,
            tradition: "mine",
            scripture: "My quotes",
            reference: quote.author ?? "My quote",
            text: quote.text,
            shortText: quote.text,
            contentType: "personal",
            language: "en",
            attribution: pinned ? "Pinned by you" : "Added by you"
        )
    }

    var teachings: [Teaching] { quotes.map { Self.teaching($0) } }

    var pinnedTeaching: Teaching? {
        quotes.first { $0.id == pinned }.map { Self.teaching($0, pinned: true) }
    }
}

/// Native mirror of `lib/services/teaching_service.dart`. The selection rule
/// must stay identical so the app and widgets always show the same teaching.
/// With k traditions chosen, each sorted by id, in the app's order:
///
///   dayNumber = whole days from 2025-01-01 to the local calendar date
///   library   = libraries[dayNumber mod k]          (they take turns daily)
///   index     = floor(dayNumber / k) mod library.count
///
/// "My quotes" counts as a tradition when there are any, and a pinned quote
/// replaces the rotation altogether.
struct TeachingStore {
    let libraries: [[Teaching]]

    /// Shown every day instead of the rotation, until unpinned.
    let pinned: Teaching?

    init(teachings: [Teaching]) {
        self.init(libraries: [teachings])
    }

    init(libraries: [[Teaching]], pinned: Teaching? = nil) {
        self.libraries = libraries.map { $0.sorted { $0.id < $1.id } }
        self.pinned = pinned
    }

    /// The app's order for traditions; must match the `Tradition` enum.
    static let traditionOrder = ["buddhism", "christianity", "hinduism", "islam", "mine"]

    /// Loads the JSON copied into the extension bundle from `assets/teachings/`.
    static func load(tradition: String = "buddhism", bundle: Bundle = .main) -> TeachingStore? {
        load(traditions: [tradition], bundle: bundle)
    }

    /// Loads and mixes several traditions, e.g. as saved: "buddhism,islam",
    /// with [quotes] as "mine". Unknown ids are skipped, as is "mine" without
    /// any quotes; if that leaves nothing, Buddhism's are used, as in the app.
    static func load(
        traditions: [String], quotes: MyQuotes? = nil, bundle: Bundle = .main
    ) -> TeachingStore? {
        func book(_ id: String) -> [Teaching]? {
            guard
                let url = bundle.url(forResource: id, withExtension: "json"),
                let data = try? Data(contentsOf: url),
                let library = try? JSONDecoder().decode(TeachingLibrary.self, from: data),
                !library.teachings.isEmpty
            else { return nil }
            return library.teachings
        }

        let wanted = Set(traditions.map { $0.trimmingCharacters(in: .whitespaces) })
        var libraries = traditionOrder.filter(wanted.contains).compactMap { id -> [Teaching]? in
            guard id == "mine" else { return book(id) }
            let mine = quotes?.teachings ?? []
            return mine.isEmpty ? nil : mine
        }
        if libraries.isEmpty, let buddhism = book("buddhism") { libraries = [buddhism] }
        let pinned = quotes?.pinnedTeaching
        if libraries.isEmpty && pinned == nil { return nil }
        return TeachingStore(libraries: libraries, pinned: pinned)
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
        if let pinned { return pinned }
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

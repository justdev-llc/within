import WidgetKit

struct TeachingEntry: TimelineEntry {
    let date: Date
    let teaching: Teaching
    /// A friend's note, shown instead of the teaching until it expires.
    var note: FriendNote? = nil
}

/// Hands WidgetKit a week of entries, one per local midnight, so the widget
/// rolls over to the next teaching each day without the app ever running.
/// While someone is signed in it also asks to be reloaded every 15 minutes,
/// fetching their newest note from a friend each time.
struct TeachingTimelineProvider: TimelineProvider {
    static let daysAhead = 7

    /// How often to look for new notes. iOS treats this as a request and
    /// spaces reloads out to fit the widget's daily budget.
    static let noteCheckInterval: TimeInterval = 15 * 60

    /// Shown if the bundled JSON is somehow missing, so the widget is never blank.
    static let fallback = Teaching(
        id: "fallback",
        tradition: "buddhism",
        scripture: "Dhammapada",
        reference: "Dhammapada 5",
        text: "Hatred is never ended by hatred. By non-hatred alone it ends.",
        shortText: "Hatred is never ended by hatred. By non-hatred alone it ends.",
        contentType: "paraphrase",
        language: "en",
        attribution: nil
    )

    /// The traditions chosen in the app (saved by `WidgetService.setTraditions`
    /// as e.g. "buddhism,islam"), read on every reload so a change shows up
    /// straight away.
    /// Their own quotes come from `WidgetService.saveQuotes`.
    private var store: TeachingStore? {
        let defaults = UserDefaults(suiteName: NoteFetcher.appGroup)
        let saved = defaults?.string(forKey: "tradition") ?? "buddhism"
        let traditions = saved.split(separator: ",").map(String.init)
        let quotes = MyQuotes.decode(defaults?.string(forKey: "myQuotes"))
        // This phone's own order, from `WidgetService.shuffleSeed`.
        let seed = defaults?.string(forKey: "shuffleSeed").flatMap { UInt32($0) } ?? 0
        return TeachingStore.load(traditions: traditions, quotes: quotes, seed: seed)
            ?? TeachingStore.load()
    }

    private func teaching(for date: Date) -> Teaching {
        teaching(for: date, from: store)
    }

    private func teaching(for date: Date, from store: TeachingStore?) -> Teaching {
        store?.teaching(for: date) ?? Self.fallback
    }

    func placeholder(in context: Context) -> TeachingEntry {
        TeachingEntry(date: .now, teaching: teaching(for: .now))
    }

    /// Snapshots must be quick, so use the saved note rather than fetching.
    func getSnapshot(in context: Context, completion: @escaping (TeachingEntry) -> Void) {
        completion(TeachingEntry(date: .now, teaching: teaching(for: .now), note: NoteFetcher.cached))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TeachingEntry>) -> Void) {
        let store = store
        Task {
            let note = await NoteFetcher.current()
            completion(Self.timeline(
                from: .now,
                note: note,
                checkForNotes: NoteFetcher.isConnected,
                teaching: { teaching(for: $0, from: store) }
            ))
        }
    }

    /// Today's entry starts now; each following entry starts at a local midnight,
    /// plus one when the note expires so the teaching comes back on time.
    /// `date(byAdding:)` from `startOfDay` handles 23/25-hour DST days correctly.
    static func timeline(
        from now: Date,
        calendar: Calendar = TeachingStore.localCalendar,
        note: FriendNote? = nil,
        checkForNotes: Bool = false,
        teaching: (Date) -> Teaching
    ) -> Timeline<TeachingEntry> {
        let today = calendar.startOfDay(for: now)
        var dates = [now]
        for offset in 1...daysAhead {
            guard let midnight = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            dates.append(midnight)
        }
        if let note, note.expiresAt > now {
            dates.append(note.expiresAt)
            dates.sort()
        }

        let entries = dates.map { date in
            TeachingEntry(
                date: date,
                teaching: teaching(date),
                note: note.flatMap { $0.expiresAt > date ? $0 : nil }
            )
        }
        // Signed in: come back soon to look for new notes. Otherwise ask for a
        // fresh week once the last midnight passes. iOS may run either later
        // than requested, but the queued entries keep the widget correct.
        let policy: TimelineReloadPolicy = checkForNotes
            ? .after(now.addingTimeInterval(noteCheckInterval))
            : .atEnd
        return Timeline(entries: entries, policy: policy)
    }
}

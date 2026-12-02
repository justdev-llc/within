import Foundation

/// A friend's note: the row `widget_note` returns, and the JSON the app caches
/// under the "note" App Group key (see `lib/services/widget_service.dart`).
struct FriendNote: Codable, Hashable {
    let id: String
    let senderName: String?
    let body: String
    let expiresAt: Date

    var from: String { senderName ?? "A friend" }

    enum CodingKeys: String, CodingKey {
        case id, body
        case senderName = "sender_name"
        case expiresAt = "expires_at"
    }
}

/// Fetches the newest note sent to whoever is signed in to the app, so notes
/// reach the widget without the app running. It calls the `widget_note`
/// database function with the install's widget key, which can read that one
/// note and nothing else.
enum NoteFetcher {
    /// Must match the App Group in both targets' `.entitlements` files.
    static let appGroup = "group.com.justdev.within"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// Saved by the app once someone signs in; cleared when they sign out.
    private struct Connection {
        let url: URL
        let apiKey: String
        let widgetKey: String
    }

    private static var connection: Connection? {
        guard
            let defaults,
            let base = defaults.string(forKey: "supabaseUrl"),
            let url = URL(string: base)?.appending(path: "rest/v1/rpc/widget_note"),
            let apiKey = defaults.string(forKey: "supabaseKey"), !apiKey.isEmpty,
            let widgetKey = defaults.string(forKey: "widgetKey"), !widgetKey.isEmpty
        else { return nil }
        return Connection(url: url, apiKey: apiKey, widgetKey: widgetKey)
    }

    /// Whether anyone is signed in, i.e. whether there's anything to poll for.
    static var isConnected: Bool { connection != nil }

    /// The note to show now: fresh from Supabase when reachable, otherwise the
    /// one the app last handed over. Nil when signed out or there's no note.
    static func current(now: Date = .now) async -> FriendNote? {
        guard let connection else { return nil }
        let note: FriendNote?
        do {
            note = try await fetch(connection)
            save(note)
        } catch {
            note = cached
        }
        guard let note, note.expiresAt > now else { return nil }
        return note
    }

    /// The note the app (or the last fetch) saved, for snapshots and offline.
    static var cached: FriendNote? {
        guard
            isConnected,
            let json = defaults?.string(forKey: "note"),
            let data = json.data(using: .utf8),
            let note = try? decoder.decode(FriendNote.self, from: data),
            note.expiresAt > .now
        else { return nil }
        return note
    }

    private static func fetch(_ connection: Connection) async throws -> FriendNote? {
        var request = URLRequest(url: connection.url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue(connection.apiKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["widget_key": connection.widgetKey])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw URLError(.badServerResponse)
        }
        return try decoder.decode([FriendNote].self, from: data).first
    }

    private static func save(_ note: FriendNote?) {
        guard let defaults else { return }
        if let note, let data = try? encoder.encode(note) {
            defaults.set(String(decoding: data, as: UTF8.self), forKey: "note")
        } else {
            defaults.removeObject(forKey: "note")
        }
    }

    // Postgres sends "2026-12-02T09:30:00.123456+00:00"; Dart sends
    // "2026-12-02T09:30:00.123Z". Accept both, with or without fractions.
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = parseDate(text) else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Unreadable date \(text)"
                ))
            }
            return date
        }
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(withFractions.string(from: date))
        }
        return encoder
    }()

    private static let withFractions: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let withoutFractions = ISO8601DateFormatter()

    static func parseDate(_ text: String) -> Date? {
        withFractions.date(from: text) ?? withoutFractions.date(from: text)
    }
}

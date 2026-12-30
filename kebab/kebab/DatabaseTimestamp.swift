import Foundation
import Supabase

/// Keep the database's explicit offset. Legacy timestamp strings without an
/// offset continue to mean UTC, matching the original PostgREST client.
nonisolated enum DatabaseTimestamp {
    static let utc = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    static func parse(_ value: String) throws -> Date {
        if let zoned = try? utc.parse(value) { return zoned }
        return try utc.parse(value + "Z")
    }

    static func options() -> SupabaseClientOptions {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            do {
                return try parse(value)
            } catch {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid database timestamp")
            }
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(utc.format(date))
        }
        return SupabaseClientOptions(db: .init(encoder: encoder, decoder: decoder))
    }
}

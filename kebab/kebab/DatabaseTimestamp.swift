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

    /// Occurrence keys are compared to PostgreSQL timestamptz values, whose
    /// precision exceeds the general ISO formatter's three fractional digits.
    static func microsecondString(_ value: Date) -> String {
        let microsPerSecond: TimeInterval = 1_000_000
        let total = microseconds(value)
        let seconds = floor(total / microsPerSecond)
        let instant = Date(timeIntervalSince1970: seconds)
        let fraction = Int(total - seconds * microsPerSecond)
        return String(instant.ISO8601Format().dropLast()) + String(format: ".%06dZ", fraction)
    }

    static func microseconds(_ value: Date) -> TimeInterval {
        (value.timeIntervalSince1970 * 1_000_000).rounded()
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

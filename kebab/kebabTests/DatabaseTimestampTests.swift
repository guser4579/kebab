import Foundation
import Testing
@testable import kebab

struct DatabaseTimestampTests {
    @Test(arguments: ["2026-12-30T16:42:39.125000-05:00", "2026-12-30T21:42:39.125Z",
                      "2026-12-30T21:42:39.125", "2026-12-31T03:12:39.125+05:30"])
    func databaseDecodingPreservesTheInstant(_ value: String) throws {
        struct Record: Decodable { let createdAt: Date }
        let options = DatabaseTimestamp.options()
        let data = Data("{\"createdAt\":\"\(value)\"}".utf8)
        let record = try options.db.decoder.decode(Record.self, from: data)
        #expect(DatabaseTimestamp.utc.format(record.createdAt) == "2026-12-30T21:42:39.125Z")
    }

    @Test func databaseWritesCarryAnExplicitOffset() throws {
        let options = DatabaseTimestamp.options()
        let instant = try DatabaseTimestamp.parse("2026-12-30T16:42:39.125-05:00")
        let encoded = try options.db.encoder.encode(instant)
        #expect(String(decoding: encoded, as: UTF8.self) == "\"2026-12-30T21:42:39.125Z\"")
    }
}

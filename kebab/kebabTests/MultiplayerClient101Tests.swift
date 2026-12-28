import Foundation
import Testing
@testable import kebab

@Suite("Client 101 profile attribution")
struct MultiplayerClient101Tests {
    @Test(arguments: [
        ("Avery Fox", "AF"), ("  Blake  ", "B"), ("Anne-Marie", "AM"),
        ("Élodie Hansen", "ÉH"), ("李 王", "李王"), ("🫛", "?")
    ])
    func avatarInitials(name: String, expected: String) {
        #expect(EntryIdentity.Person(name: name).initials == expected)
    }

    @Test("Identity arrives with feed and thread rows and survives local entry patches")
    func hydratedEntry() throws {
        let key = "\(UUID().uuidString)/avatar-\(UUID().uuidString).jpg".lowercased()
        let data = Data("""
            {"id":"\(UUID())","user_id":"\(UUID())","content":"Seed",
             "created_at":0,"is_content_hidden":false,"feed_order_at":"2026-01-01T00:00:00.123456Z",
             "identity":{"author":{"name":"Avery Fox","avatar_path":"\(key)"},
                         "sharer":{"name":"Blake Woods"}}}
            """.utf8)
        let row = try JSONDecoder().decode(FeedPageRow.self, from: data)
        let hydrated = try JSONDecoder().decode(Entry.self, from: data)
        let patched = hydrated.withResurfaceCount(3).withContent("Updated").withCommentCount(2)
        #expect(row.entry.identity == hydrated.identity)
        #expect(row.feedOrderAtRaw == "2026-01-01T00:00:00.123456Z")
        #expect(patched.identity?.author.avatar_path == key)
        #expect(patched.identity?.sharer?.initials == "BW")
        #expect(try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(patched)).identity == patched.identity)
    }

    @Test("Legacy feed cache entries still decode without attribution")
    func legacyCachedEntry() throws {
        let data = Data("""
            {"id":"\(UUID())","user_id":"\(UUID())","content":"Legacy",
             "created_at":0,"is_content_hidden":false}
            """.utf8)
        #expect(try JSONDecoder().decode(Entry.self, from: data).identity == nil)
    }
}

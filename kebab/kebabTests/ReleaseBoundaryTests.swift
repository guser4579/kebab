import Foundation
import Testing
@testable import kebab

@MainActor struct ReleaseBoundaryTests {
    @Test func keepLinkTextAndRejectNonWebDestinations() {
        let note = "  Wednesday\n\n  https://example.org/path?q=2,  then lunch.\n"
        let extracted = FeedViewModel.extractFirstLink(from: note)
        #expect(extracted.content == note)
        #expect(extracted.attachment?.url == "https://example.org/path?q=2")
        for raw in ["http://localhost/note", "http://192.168.1.2/a", "https://journal.local/a", "http://[::1]/"] {
            #expect(URL(string: raw)?.webDestination != nil)
            #expect(URL(string: raw)?.automaticPreviewURL == nil)
        }
        for raw in ["file:///test", "mailto:user@example.invalid", "custom:abc", "https://user:pw@example.invalid/"] {
            #expect(URL(string: raw)?.webDestination == nil)
        }
    }

    @Test func temporaryImageFailuresCanRetryAndOldSessionsCannotRestoreMisses() {
        let url = URL(string: "https://example.invalid/asset")!
        ImageLoadFailures.reset()
        for status in [401, 403, 408, 429, 500] {
            ImageLoadFailures.record(url, status: status)
            #expect(!ImageLoadFailures.contains(url))
        }
        ImageLoadFailures.record(url, status: 404)
        #expect(ImageLoadFailures.contains(url))
        let old = ImageLoadFailures.generation
        ImageLoadFailures.reset()
        #expect(ImageLoadFailures.generation != old && !ImageLoadFailures.contains(url))
    }

    @Test func retiringOneOwnerPreservesOtherAndUnattributedCaptures() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = OutboxStore(directory: dir)
        let a = UUID(), b = UUID()
        _ = try store.enqueue(content: "A", images: [], linkURL: nil, collectionId: nil, authorUserId: a)
        let foreign = try store.enqueue(content: "B", images: [], linkURL: nil, collectionId: nil, authorUserId: b)
        let legacy = try store.enqueue(content: "legacy", images: [], linkURL: nil, collectionId: nil, authorUserId: nil)
        store.purge(owner: a)
        #expect(Set(store.loadAll().map(\.id)) == [foreign.id, legacy.id])
    }

    @Test func imageCachePrunesOldBytesFirst() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for i in 0..<4 {
            let url = dir.appendingPathComponent(String(i))
            try Data(repeating: 0, count: 8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(Double(i) - 10)], ofItemAtPath: url.path)
        }
        ImageDiskCache.trim(directory: dir, budget: 16, fileLimit: 3)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(Set(files) == ["2", "3"])
    }
}

import Testing
import UIKit
@testable import kebab

@MainActor
struct ComposerPhotoDraftTests {
    private func photo(_ color: UIColor) throws -> PendingImage {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        return PendingImage(image: image, jpegData: try #require(image.jpegData(compressionQuality: 0.9)))
    }

    private func waitUntil(_ ready: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(4)
        while !ready() && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(5)) }
        try #require(ready())
    }

    @Test func outOfOrderCompletionSurvivesFailedHandoffAndRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OutboxStore(directory: directory)
        let owner = UUID()
        let draft = ComposerPhotoDraft(store: store)
        draft.configure(owner: owner)
        let first = try photo(.red), second = try photo(.blue)
        var gate: CheckedContinuation<Void, Never>?
        draft.add {
            await withCheckedContinuation { gate = $0 }
            return first
        }
        draft.add { second }
        try await waitUntil { gate != nil && draft.slots.last?.image != nil }
        #expect(draft.blocksSend && draft.readyRecord == nil)
        let reopenedDuringImport = ComposerPhotoDraft(store: store)
        reopenedDuringImport.configure(owner: owner)
        #expect(reopenedDuringImport.slots.compactMap { $0.image?.jpegData } == [second.jpegData])
        gate?.resume()
        try await waitUntil { !draft.blocksSend }
        let record = try #require(draft.readyRecord)
        let target = directory.appendingPathComponent(record.id.uuidString + ".json")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        #expect(throws: (any Error).self) {
            try store.enqueue(content: "first", images: [], linkURL: nil, collectionId: nil,
                              authorUserId: owner, photoDraft: record)
        }
        try FileManager.default.removeItem(at: target)
        #expect(store.loadAll().isEmpty)
        #expect(draft.slots.compactMap { $0.image?.jpegData } == [first.jpegData, second.jpegData])

        let reopened = ComposerPhotoDraft(store: store)
        reopened.configure(owner: owner)
        #expect(reopened.slots.compactMap { $0.image?.jpegData } == [first.jpegData, second.jpegData])
        let entry = try store.enqueue(content: "edited", images: [], linkURL: nil, collectionId: nil,
                                      authorUserId: owner, photoDraft: try #require(reopened.readyRecord))
        #expect(try store.loadPhotoDraft(owner: owner) == nil)
        #expect(try store.loadImageDatas(for: entry) == [first.jpegData, second.jpegData])
        #expect(store.loadAll().map(\.id) == [record.id])
    }

    @Test func retiredSlotsCannotAffectAnotherDraftOrAccount() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OutboxStore(directory: directory)
        let owner = UUID(), other = UUID()
        let draft = ComposerPhotoDraft(store: store)
        draft.configure(owner: owner)
        let stale = try photo(.red), current = try photo(.blue)
        var gates = [CheckedContinuation<Void, Never>]()
        var returns = 0
        for _ in 0..<5 {
            draft.add {
                await withCheckedContinuation { gates.append($0) }
                returns += 1
                return stale
            }
        }
        try await waitUntil { gates.count == 4 }
        #expect(draft.slots.count == 4 && draft.blocksSend)
        draft.remove(draft.slots[0].id)
        draft.configure(owner: other)
        draft.add { current }
        try await waitUntil { !draft.blocksSend }
        for gate in gates { gate.resume() }
        try await waitUntil { returns == 4 }
        #expect(draft.slots.compactMap { $0.image?.jpegData } == [current.jpegData])
        #expect(try store.loadPhotoDraft(owner: owner) == nil)
        #expect(try store.loadPhotoDraft(owner: other)?.imageFilenames.count == 1)
        let last = try #require(draft.slots.first)
        draft.remove(last.id)
        #expect(try store.loadPhotoDraft(owner: other) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.imageURL(for: last.filename).path))
    }
}

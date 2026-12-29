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

extension ComposerPhotoDraftTests {
    @Test("A reply's photos and files restore in their own draft and move into one outbox write")
    func scopedAttachmentHandoff() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OutboxStore(directory: directory)
        let owner = UUID()
        let parentID = UUID()
        let scope = parentID.uuidString
        let photos = ComposerPhotoDraft(store: store, scope: scope)
        photos.configure(owner: owner)
        let image = try photo(.blue)
        photos.add { image }
        try await waitUntil { !photos.blocksSend }

        let source = directory.appendingPathComponent("notes.txt")
        try Data("Fixture attachment".utf8).write(to: source)
        let files = ComposerFileStager(store: store, scope: scope)
        files.configure(owner: owner)
        files.add(importedFile: source)
        try await waitUntil { !files.isStaging && files.readyFiles.count == 1 }

        let restoredFiles = ComposerFileStager(store: store, scope: scope)
        restoredFiles.configure(owner: owner)
        let restoredPhotos = ComposerPhotoDraft(store: store, scope: scope)
        restoredPhotos.configure(owner: owner)
        let parent = Entry(id: parentID, user_id: UUID(), parent_id: nil, root_id: parentID,
                           depth: 0, content: "Parent", created_at: Date(), pinned_at: nil, isContentHidden: false,
                           comment_count: nil, resurface_count: 0, fire_count: 0, attachments: nil, collection_id: nil,
                           collection_name: nil, collection_parent_id: nil, collection_parent_name: nil,
                           share_context_id: UUID())
        let file = try #require(restoredFiles.readyFiles.first)
        let slot = try #require(restoredPhotos.slots.first)
        #expect(try store.loadPhotoDraft(owner: owner) == nil)
        #expect(store.draftFiles(owner: UUID(), scope: scope).isEmpty)
        #expect(store.draftFiles(owner: owner, scope: "edit-" + scope).isEmpty)

        let order = [file.id, slot.id]
        let queued = try store.enqueue(content: "- [x] Notes", images: [], files: [file], linkURL: nil,
                                       collectionId: nil, authorUserId: owner, photoDraft: restoredPhotos.readyRecord,
                                       photoScope: scope, discussion: .init(kind: .reply, entry: parent),
                                       attachmentOrder: order)
        #expect(try store.loadPhotoDraft(owner: owner, scope: scope) == nil)
        #expect(store.draftFiles(owner: owner, scope: scope).isEmpty)
        let reopenedStore = OutboxStore(directory: directory)
        let restored = try #require(reopenedStore.loadAll().first)
        #expect(restored.id == queued.id)
        #expect(restored.discussion?.kind == .reply)
        #expect(restored.discussion?.entry.id == parentID)
        #expect(restored.attachmentOrder == order)
        reopenedStore.sweepOrphanedFiles(keeping: [restored])
        #expect(try reopenedStore.loadImageDatas(for: restored) == [image.jpegData])
        #expect(FileManager.default.fileExists(atPath: reopenedStore.fileURL(for: file.localFilename).path))
    }

    @Test("Editor images use the private file bucket without changing legacy image references")
    func privateEditorObjectRouting() throws {
        let viewer = UUID().uuidString.lowercased()
        let uploader = UUID().uuidString.lowercased()
        let endpoint = try #require(URL(string: "https://fixture.invalid/storage/v1"))
        let path = uploader + "/" + UUID().uuidString.lowercased() + "-0.jpg"
        let photo = "editor:" + path
        let object = try #require(JournalImageObject(reference: photo, storageURL: endpoint, owner: viewer,
                                                     allowsPrivateEditorImages: true))
        #expect(object.path == path)
        #expect(object.cacheURL.absoluteString.contains("/entry-files/"))
        #expect(JournalImageObject(reference: photo, storageURL: endpoint, owner: viewer) == nil)
        #expect(AttachmentStorage.editorPath(photo, owner: viewer) == nil)
        #expect(AttachmentStorage.editorPath(photo, owner: uploader) == path)
        #expect(AttachmentStorage.editorPath("editor:" + uploader + "/../public.jpg") == nil)
    }
}

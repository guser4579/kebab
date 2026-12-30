//
//  ColdEntryTests.swift
//  kebabTests
//
//  Roots beyond the loaded feed pages live only in the corpus mirror, and an
//  Explore lens is mostly made of them. They must render with the feed's own
//  facts, and an in-place patch must never turn them into new feed arrivals.
//

import Foundation
import Supabase
import Testing
@testable import kebab

@MainActor
struct ColdEntryTests {

    private static func root(id: UUID = UUID(), commentCount: Int? = nil) -> Entry {
        Entry(
            id: id,
            user_id: UUID(),
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: "old thought",
            created_at: Date(timeIntervalSince1970: 1_000_000),
            pinned_at: nil,
            isContentHidden: false,
            comment_count: commentCount,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil
        )
    }

    /// No request is ever issued by the paths under test.
    private static func makeViewModel() -> FeedViewModel {
        FeedViewModel(supabase: SupabaseClient(
            supabaseURL: URL(string: "https://example.supabase.co")!,
            supabaseKey: "key"
        ))
    }

    @Test("A corpus row gains the feed's comment count and collection breadcrumb")
    func feedRepresentationFillsWhatTheCorpusOmits() {
        let parentId = UUID()
        let collectionId = UUID()

        let entry = SearchCorpusStore.feedRepresentation(
            of: Self.root(),
            commentCount: 4,
            collectionId: collectionId,
            collection: CollectionDisplayInfo(name: "Sub", parentId: parentId, parentName: "Parent")
        )

        #expect(entry.comment_count == 4)
        #expect(entry.collection_id == collectionId)
        #expect(entry.collection_name == "Sub")
        #expect(entry.collection_parent_id == parentId)
        #expect(entry.collection_parent_name == "Parent")
    }

    @Test("Stale carried values give way to what the mirror says now")
    func feedRepresentationOverridesCarriedValues() {
        let filed = Self.root(commentCount: 9)
            .withCollection(id: UUID(), name: "Old", parentId: nil, parentName: nil)

        let entry = SearchCorpusStore.feedRepresentation(
            of: filed,
            commentCount: 2,
            collectionId: nil,
            collection: nil
        )

        #expect(entry.comment_count == 2)
        #expect(entry.collection_id == nil)
        #expect(entry.collection_name == nil)
    }

    @Test("A patch to a cold row stays local and never reaches the feeds")
    func coldPatchNeverBecomesAnArrival() {
        let viewModel = Self.makeViewModel()
        var fannedOut: [Entry] = []
        var mirrored: [Entry] = []
        viewModel.entryResolver = { _ in nil }
        viewModel.onEntryChanged = { fannedOut.append($0) }
        viewModel.onColdEntryChanged = { mirrored.append($0) }

        let cold = Self.root().withFireCount(1)
        viewModel.publishInPlacePatch(cold)

        #expect(fannedOut.isEmpty)
        #expect(mirrored == [cold])
    }

    @Test("A patch to a warm row fans out as it always did")
    func warmPatchFansOut() {
        let viewModel = Self.makeViewModel()
        let warm = Self.root()
        var fannedOut: [Entry] = []
        var mirrored: [Entry] = []
        viewModel.entryResolver = { _ in warm }
        viewModel.onEntryChanged = { fannedOut.append($0) }
        viewModel.onColdEntryChanged = { mirrored.append($0) }

        let patched = warm.withFireCount(1)
        viewModel.publishInPlacePatch(patched)

        #expect(fannedOut == [patched])
        #expect(mirrored.isEmpty)
    }

    @Test(arguments: [false, true])
    func contentReadPreservesCollectionThroughFeedAndCache(isSubcollection: Bool) throws {
        let original = Self.root(commentCount: 3)
        let parentID = UUID()
        let membership = isSubcollection ? UUID() : parentID
        let filed = original.withCollection(id: membership, name: isSubcollection ? "Child" : "Parent",
                                            parentId: isSubcollection ? parentID : nil,
                                            parentName: isSubcollection ? "Parent" : nil)
        let attachment = EntryAttachment(type: "link", url: "https://example.com", title: "Example",
                                         favicon_url: nil, image_url: nil)
        let response = original.withContent("Edited body", revision: 1).withAttachments([attachment])
        let saved = filed.mergingContentRead(response)
        let restored = try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(saved))

        #expect(FeedScope.parent(parentID).matches(filed))
        #expect(FeedScope.parent(parentID).matches(saved))
        #expect(FeedScope.parent(parentID).matches(restored))
        #expect(restored.content == "Edited body")
        #expect(restored.attachments == [attachment])
        #expect(restored.collection_id == filed.collection_id)
        #expect(restored.collection_name == filed.collection_name)
        #expect(restored.collection_parent_id == filed.collection_parent_id)
        #expect(restored.collection_parent_name == filed.collection_parent_name)
        if isSubcollection { #expect(FeedScope.sub(membership).matches(restored)) }
    }

    @Test func contentReadPreservesExplicitMembershipChangeAndNewerContent() {
        let original = Self.root()
        let filed = original.withCollection(id: UUID(), name: "Previous", parentId: nil, parentName: nil)
        let relocated = filed.withCollection(id: UUID(), name: "Current", parentId: UUID(), parentName: "Parent")
        let removed = relocated.withCollection(id: nil, name: nil, parentId: nil, parentName: nil)
        let content = original.withContent("Server content", revision: 2)
        #expect(relocated.mergingContentRead(content).collection_id == relocated.collection_id)
        #expect(removed.mergingContentRead(content).collection_id == nil)

        let committed = relocated.mergingContentRead(content)
        #expect(committed.mergingContentRead(original.withContent("Stale", revision: 1)) == committed)
        #expect(committed.mergingContentRead(Self.root()) == committed)
    }

    @Test("Reconcile adopts an unknown row that matches its scope")
    func reconcileAdoptsUnknownRows() {
        // Pins WHY cold patches bypass onEntryChanged: reconcile treats any
        // unknown row that matches its scope as a new arrival.
        let store = FeedStore(
            supabase: SupabaseClient(
                supabaseURL: URL(string: "https://example.supabase.co")!,
                supabaseKey: "key"
            ),
            scope: .sub(UUID())
        )
        let collectionId: UUID
        if case .sub(let id) = store.scope { collectionId = id } else { return }
        let cold = Self.root().withCollection(id: collectionId, name: "Sub", parentId: nil, parentName: nil)

        store.reconcile(cold)

        #expect(store.entry(id: cold.id) != nil)
    }
}

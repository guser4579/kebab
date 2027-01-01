import Foundation
import Testing
import UIKit
@testable import kebab

@Suite("Retrieval and Search 141")
struct RetrievalSearchTests {
    @Test func suppliedIconsAreTheOnlyFolderAndRandomAssets() {
        #expect(UIImage(named: "folder-01") != nil)
        #expect(UIImage(named: "shuffle") != nil)
        for retired in ["folder", "folder-minus", "add-collection", "dices"] {
            #expect(UIImage(named: retired) == nil)
        }
    }

    @Test func searchHeaderUsesTheOpticalGapAndAFullHitTarget() {
        let visualEnd = Style.Layout.entryContentPadding + SearchGeometry.chevronWidth
        #expect(Style.Icon.actionHit + SearchGeometry.backToFieldSpacing - visualEnd == 24)
        #expect(SearchGeometry.shortcutGap == 16)
    }

    @Test @MainActor func freshSearchResultsStartAtArchiveDefaults() {
        let results = SearchResultsModel()
        #expect(results.filters == SearchFilters())
        #expect(results.anchor == nil)
        #expect(results.expanded.isEmpty)
    }

    @Test(arguments: SearchFilterFacet.allCases)
    func applyingAndClearingOnlyChangesThatFacet(_ facet: SearchFilterFacet) {
        let all = SearchFilters(collectionID: UUID(), object: .comments, audience: .shared,
                                personID: UUID(), personRole: .participant, content: .checklist,
                                dateField: .activity, from: Date(timeIntervalSince1970: 1),
                                until: Date(timeIntervalSince1970: 90), sort: .active)
        var cleared = all
        switch facet {
        case .collection: cleared.collectionID = nil
        case .content: cleared.content = .any
        case .results: cleared.object = .all
        case .access: cleared.audience = .all
        case .person:
            cleared.personID = nil
            cleared.personRole = .author
        case .date:
            cleared.dateField = .created
            cleared.from = nil
            cleared.until = nil
        case .sort: cleared.sort = .match
        }
        #expect(all.applying(facet, from: .init()) == cleared)
        #expect(cleared.applying(facet, from: all) == all)
    }

    @Test func theSharedRevealCurveRisesMonotonicallyAndEasesOut() {
        let positions = (0...20).map { Style.Animation.verticalRevealProgress(Double($0) / 20) }
        #expect(Style.Animation.verticalRevealDuration == 0.2)
        #expect(positions.first == 0)
        #expect(positions.last == 1)
        #expect(zip(positions, positions.dropFirst()).allSatisfy { $0.0 < $0.1 })
        #expect(positions[10] > 0.5)
    }

    @Test func recentAttachmentOrderPreservesCanonicalNeighbors() {
        let image = EntryAttachment(type: "image", url: "editor:a/photo.jpg", title: nil, favicon_url: nil, image_url: nil)
        let link = EntryAttachment(type: "link", url: "https://example.com", title: "Article", favicon_url: nil, image_url: nil)
        let previous = entry("Earlier photo", created: Date(timeIntervalSince1970: 30), attachments: [image])
        let current = entry("Later photo", created: Date(timeIntervalSince1970: 40), attachments: [image, image, link])
        let text = entry("No attachments", created: Date(timeIntervalSince1970: 50))
        #expect(SearchRecentKind.allCases.map(\.rawValue) == ["images", "links", "files"])
        #expect(SearchRecentKind.images.entries(in: [text, previous, current]).map(\.id) == [current.id, previous.id])
        #expect(SearchRecentKind.links.entries(in: [previous, current, text]).map(\.id) == [current.id])
        #expect(SearchRecentKind.files.entries(in: [previous, current, text]).isEmpty)
        let page = SearchRecentPage(id: current.id, orderedIDs: [current.id, previous.id])
        #expect(page.neighbors(of: current.id, direction: 1) == [previous.id])
        #expect(page.neighbors(of: previous.id, direction: -1) == [current.id])
        #expect(page.neighbors(of: previous.id, direction: 1).isEmpty)
    }

    @Test func exactBeforeExpandedWithNoEngagementBoost() async {
        let exact = entry("Foxen process, making work more autonomous")
        let related = entry("Foxen workflow for delegating tasks so the team can work independently",
                            resurfaced: 1_000)
        let irrelevant = entry("Baltimore harbor photographs", resurfaced: 9_999)
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [related, irrelevant, exact], membership: [:], collectionNames: [:]))
        let ranked = await engine.search(rawQuery: "Foxen process")
        #expect(ranked.results.map(\.id) == [exact.id, related.id])
        let paraphrase = await engine.search(rawQuery: "Foxen procedure independent tasks")
        #expect(paraphrase.results.map(\.id) == [related.id])
        #expect(!paraphrase.results.contains { $0.id == irrelevant.id })
    }

    @Test func typoAndRememberedFragmentProduceRecognizableSnippets() async {
        let saved = entry("Opening line\nThe Baltimore waterfront walk ended with crabcakes.\nPack a coat.")
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [saved], membership: [:], collectionNames: [:]))
        let query = await engine.search(rawQuery: "Baltimroe")
        #expect(query.results.first?.id == saved.id)
        #expect(query.clarification == "baltimore")
        let fragment = await engine.search(rawQuery: "waterfront coat")
        #expect(fragment.results.first?.snippet.highlights.count == 2)
        #expect(fragment.results.first?.snippet.text.contains("crabcakes") == true)
    }

    @Test func exactNestedMatchesGroupAndDoNotOutliveTheirRoot() async {
        let root = entry("A saved travel itinerary")
        let first = entry("Harbor ferry checklist", parent: root)
        let nested = entry("Harbor timetable was updated", parent: first)
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [root, first, nested], membership: [:], collectionNames: [:]))
        let result = await engine.search(rawQuery: "harbor")
        let groups = SearchResultGroup.grouping(result.results)
        #expect(groups.map(\.id) == [root.id])
        #expect(Set(groups.flatMap(\.matches).map(\.id)) == Set([first.id, nested.id]))
        #expect(groups[0].matches.allSatisfy { $0.root?.id == root.id })
        await engine.update(snapshot: .init(entries: [first, nested], membership: [:], collectionNames: [:]))
        #expect(await engine.search(rawQuery: "harbor").isEmpty)
    }

    @Test func facetUsesParentScopeExactAuthorAttachmentAndEditDate() async {
        let collection = UUID(), child = UUID(), different = UUID()
        let owner = UUID(), collaborator = UUID(), context = UUID()
        let creation = Date(timeIntervalSince1970: 1_700_000_000)
        let edited = creation.addingTimeInterval(86400)
        let root = entry("Workshop ideas", owner: owner, context: context, created: creation)
        let reply = entry("Workshop discussion", owner: collaborator, parent: root, context: context,
                          created: creation, edited: edited,
                          attachments: [.init(type: "link", url: "https://example.com/a", title: "Reading",
                                              favicon_url: nil, image_url: nil)])
        let other = entry("Workshop alternate", owner: collaborator)
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [root, reply, other],
                                           membership: [root.id: child, other.id: different],
                                           collectionNames: [collection: "Research", child: "Workshops", different: "Misc"],
                                           collectionParents: [child: collection]))
        let options = SearchFilters(collectionID: collection, object: .comments, audience: .shared, personID: collaborator,
                                    personRole: .author, content: .link, dateField: .edited,
                                    from: creation, until: edited.addingTimeInterval(1))
        let response = await engine.search(rawQuery: "Workshop", filters: options)
        #expect(response.results.map(\.id) == [reply.id])
        #expect(response.results.first?.collectionName == "Research / Workshops")
        let label = await engine.search(rawQuery: "Research Workshops")
        #expect(label.collections.map(\.id) == [child])
    }

    @Test func silentParticipantsAreResolvedFromScopedRoster() async {
        let author = UUID(), member = UUID(), context = UUID()
        let root = entry("A letter about paints", owner: author, context: context)
        let unrelated = entry("A different letter about paints", owner: author)
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [root, unrelated], membership: [:], collectionNames: [:],
            participants: [root.id: [.init(name: "Maya Flores", person_id: member)]]))
        let answer = await engine.search(rawQuery: "Maya Flores")
        #expect(answer.results.map(\.id) == [root.id])
        let byParticipant = await engine.search(rawQuery: "paints", filters: .init(personID: member, personRole: .participant))
        #expect(byParticipant.results.map(\.id) == [root.id])
        let byAuthor = await engine.search(rawQuery: "paints", filters: .init(personID: member))
        #expect(byAuthor.isEmpty)
    }

    @Test func attachmentOnlyCluesIdentifyTheMatchedSource() async {
        let link = entry("Saved for later", attachments: [
            .init(type: "link", url: "https://example.com/report", title: "Wetland field guide", favicon_url: nil, image_url: nil)
        ])
        let photo = entry("", attachments: [
            .init(type: "image", url: "https://example.com/photo", title: nil, favicon_url: nil, image_url: nil)
        ])
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [link, photo], membership: [:], collectionNames: [:]))
        let named = await engine.search(rawQuery: "Wetland")
        #expect(named.results.first?.snippet.text == "Wetland field guide")
        #expect(named.results.first?.snippet.highlights == [0..<7])
        let media = await engine.search(rawQuery: "photo")
        #expect(media.results.first?.id == photo.id)
        #expect(media.results.first?.snippet.text == "Photo")
        #expect(media.results.first?.snippet.highlights == [0..<5])
    }

    @Test func backgroundRevalidationKeepsSurvivingResultOrder() async {
        let first = entry("Transit ferry"), second = entry("Transit schedule"), third = entry("Transit notes")
        let engine = SearchEngine()
        await engine.update(snapshot: .init(entries: [first, second], membership: [:], collectionNames: [:]))
        let original = await engine.search(rawQuery: "Transit")
        await engine.update(snapshot: .init(entries: [third, first, second], membership: [:], collectionNames: [:]))
        let refresh = await engine.search(rawQuery: "Transit")
        #expect(refresh.preservingOrder(from: original).results.map(\.id) == original.results.map(\.id) + [third.id])
    }

    @Test func randomUsesAnArchivePassAndAvoidsImmediateRepeatsAcrossPasses() {
        var random = ArchiveRandom()
        let entries = (0..<8).map { entry("Archive entry \($0)", context: $0.isMultiple(of: 2) ? UUID() : nil) }
        var generator = SystemRandomNumberGenerator()
        var picks: [UUID] = []
        for _ in 0..<16 {
            guard let next = random.pick(from: entries, current: picks.last, membership: [:], using: &generator) else {
                Issue.record("A new Random pick was available")
                return
            }
            random.record(next.id)
            picks.append(next.id)
        }
        #expect(Set(picks.prefix(8)).count == 8)
        #expect(Set(picks.suffix(8)).count == 8)
        #expect(zip(picks, picks.dropFirst()).allSatisfy { $0 != $1 })
        #expect(random.pick(from: [entries[0]], current: entries[0].id, membership: [:], using: &generator) == nil)
    }

    private func entry(_ text: String, owner: UUID = UUID(), parent: Entry? = nil, context: UUID? = nil,
                       created: Date = .now, edited: Date? = nil, resurfaced: Int = 0,
                       attachments: [EntryAttachment]? = nil) -> Entry {
        Entry(id: UUID(), user_id: owner, parent_id: parent?.id, root_id: parent.map { $0.root_id ?? $0.id },
              depth: parent.map { $0.depth + 1 } ?? 0, content: text, created_at: created,
              pinned_at: nil, isContentHidden: false, comment_count: nil, resurface_count: resurfaced,
              fire_count: 0, attachments: attachments, collection_id: nil, collection_name: nil,
              collection_parent_id: nil, collection_parent_name: nil, share_context_id: context, updated_at: edited)
    }
}

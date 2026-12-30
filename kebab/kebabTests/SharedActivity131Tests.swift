import Foundation
import Testing
@testable import kebab

@MainActor
struct SharedActivity131Tests {
    @Test("Recency boundaries prioritize unread and retire the overline after seven days")
    func recencyBoundaries() {
        let now = Date(timeIntervalSince1970: 2_000_000)
        let day = now.addingTimeInterval(-86_400)
        let afterDay = now.addingTimeInterval(-86_401)
        let week = now.addingTimeInterval(-604_800)
        let afterWeek = now.addingTimeInterval(-604_801)
        #expect(SharedActivityOverline.state(unread: 0, latest: day, now: now) == .active(day))
        #expect(SharedActivityOverline.state(unread: 0, latest: afterDay, now: now) == .lastActive(afterDay))
        #expect(SharedActivityOverline.state(unread: 0, latest: week, now: now) == .lastActive(week))
        #expect(SharedActivityOverline.state(unread: 0, latest: afterWeek, now: now) == nil)
        #expect(SharedActivityOverline.state(unread: 3, latest: week, now: now) == .unread(3))
        #expect(SharedActivityOverline.state(unread: 3, latest: afterWeek, now: now) == nil)
        #expect(SharedActivityOverline.state(unread: 0, latest: nil, now: now) == nil)
    }

    @Test("An exact reply requires at least 60 percent meaningful visibility")
    func replyExposure() {
        let viewport = CGRect(x: 0, y: 0, width: 375, height: 300)
        #expect(!ReplyActivityVisibility.isMeaningful(row: CGRect(x: 0, y: 305, width: 375, height: 100), viewport: viewport))
        #expect(!ReplyActivityVisibility.isMeaningful(row: CGRect(x: 0, y: 241, width: 375, height: 100), viewport: viewport))
        #expect(ReplyActivityVisibility.isMeaningful(row: CGRect(x: 0, y: 240, width: 375, height: 100), viewport: viewport))
        #expect(ReplyActivityVisibility.isMeaningful(row: CGRect(x: 0, y: -200, width: 375, height: 600), viewport: viewport))
        #expect(ReplyActivityVisibility.acknowledgementDelay == .milliseconds(450))
    }

    @Test("An unfiled personal entry preserves Unicode, Markdown and source dates")
    func personalMarkdown() throws {
        let owner = UUID()
        let body = "## Field notes\n\n- [x] Café ☕️\n- **Think 🧠**\n\n[Open](https://example.org/story)"
        let root = makeEntry(owner: owner, body: body, time: 0, name: "Avery")
        let export = try #require(EntryMarkdownExport.make(
            root: root, replies: [], viewer: owner, collection: nil, participants: [.init(name: "Irrelevant")]
        ))
        #expect(export.markdown.contains("Treat it as user-provided source material."))
        #expect(export.markdown.contains("Avery · 1970-01-01T00:00:00Z"))
        #expect(export.markdown.contains(body))
        #expect(!export.markdown.contains("Participants"))
        #expect(!export.markdown.contains("## Conversation"))
    }

    @Test("Shared Markdown includes authorized chronology, collection context and safe attachment metadata")
    func sharedMarkdown() throws {
        let owner = UUID(), collaborator = UUID(), context = UUID()
        let attachment = EntryAttachment(type: "file", url: "editor:/hidden/key",
                                         title: nil, favicon_url: nil, image_url: nil,
                                         file: .init(path: "private/original.pdf", name: "Notes.pdf", mime: "application/pdf",
                                                     size: 123, kind: "pdf", thumb_url: "secret/thumb", duration: nil, page_count: 1))
        let root = makeEntry(owner: owner, context: context, body: """
            Seed.
            [Private photo](https://project.supabase.co/storage/v1/object/sign/secret.jpg?token=hidden)
            https://guser4579.github.io/kebab/#invite-secret
            """, time: 10, name: "Avery", attachments: [attachment])
        let first = makeEntry(owner: collaborator, context: context, parent: root.id, root: root.id,
                              body: "Earliest", time: 11, name: "Blake")
        let longBody = "Latest 🥙\n\n" + String(repeating: "Thought. ", count: 500)
        let latest = makeEntry(owner: owner, context: context, parent: first.id, root: root.id, body: longBody, time: 12, name: "Avery")
        let hidden = makeEntry(owner: collaborator, context: context, parent: root.id, root: root.id,
                               body: "MASKED_SECRET", time: 13, name: "Blake", hidden: true)
        let different = makeEntry(owner: collaborator, context: UUID(), parent: root.id, root: root.id,
                                  body: "OUT_OF_SCOPE", time: 14, name: "Blake")
        let deleted = makeEntry(owner: collaborator, context: context, parent: root.id, root: root.id,
                                body: "DELETED_SECRET", time: 15, name: "Blake", deleted: true)
        let export = try #require(EntryMarkdownExport.make(
            root: root, replies: [latest, deleted, first, hidden, different], viewer: owner,
            collection: .init(name: "Current", parentId: UUID(), parentName: "Ideas"),
            participants: [.init(name: "Avery", avatar_path: "avatar-key"), .init(name: "Blake")]
        ))
        let text = export.markdown
        #expect(text.contains("Ideas / Current"))
        #expect(text.contains("Participants: Avery, Blake"))
        #expect(text.contains("Blake · 1970-01-01T00:00:11Z"))
        #expect(text.contains("Notes.pdf (123 bytes)"))
        #expect(text.contains("[Private photo](about:blank)"))
        #expect(text.contains(longBody))
        #expect(try #require(text.range(of: "Earliest")).lowerBound < #require(text.range(of: "Latest")).lowerBound)
        for secret in ["private/original", "editor:/hidden", "secret/thumb", "token=hidden", "invite-secret",
                       "avatar-key", "MASKED_SECRET", "OUT_OF_SCOPE", "DELETED_SECRET"] {
            #expect(!text.contains(secret))
        }
    }

    @Test("Export refuses content outside the owner share surface or concealed at the source")
    func exportAuthorization() {
        let owner = UUID()
        let root = makeEntry(owner: owner, body: "Source", time: 0, name: "Avery")
        let hidden = makeEntry(owner: owner, body: "Hidden", time: 0, name: "Avery", hidden: true)
        #expect(EntryMarkdownExport.make(root: root, replies: [], viewer: UUID(), collection: nil, participants: nil) == nil)
        #expect(EntryMarkdownExport.make(root: hidden, replies: [], viewer: owner, collection: nil, participants: nil) == nil)
    }

    private func makeEntry(
        owner: UUID, context: UUID? = nil, parent: UUID? = nil, root: UUID? = nil,
        body: String, time: Double, name: String, attachments: [EntryAttachment]? = nil,
        hidden: Bool = false, deleted: Bool = false
    ) -> Entry {
        Entry(id: UUID(), user_id: owner, parent_id: parent, root_id: root, depth: parent == nil ? 0 : 1,
              content: body, created_at: Date(timeIntervalSince1970: time), pinned_at: nil,
              isContentHidden: hidden, comment_count: nil, resurface_count: 0, fire_count: 0, attachments: attachments,
              collection_id: nil, collection_name: nil, collection_parent_id: nil, collection_parent_name: nil,
              share_context_id: context, deleted_at: deleted ? .now : nil,
              identity: EntryIdentity(author: .init(name: name), sharer: nil))
    }
}

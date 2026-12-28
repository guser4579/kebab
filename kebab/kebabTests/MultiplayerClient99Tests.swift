import Foundation
import Testing
@testable import kebab

@Suite("Shared entry links and controls")
struct MultiplayerClient99Tests {
    @Test("Copied links round trip through the registered app route")
    func copiedLinkRoundTrip() throws {
        let token = String(repeating: "0a", count: 32)
        let link = try #require(SharedEntryLink(token: token))
        #expect(link.url.absoluteString == "kebab-multiplayer://entry/\(token)")
        #expect(SharedEntryLink(url: link.url) == link)
        #expect(MultiplayerLink(url: link.url) == nil)
    }

    @Test("Malformed or unrelated URLs never become shared-entry links")
    func copiedLinkValidation() throws {
        let token = String(repeating: "b", count: 64)
        let malformed = [
            "https://example.org/entry/\(token)",
            "kebab-multiplayer://invite/\(token)",
            "kebab-multiplayer://entry/\(token)?unexpected=1",
            "kebab-multiplayer://entry/\(token)#extra",
            "kebab-multiplayer://name@entry/\(token)",
            "kebab-multiplayer://entry/\(token)/extra",
            "kebab-multiplayer://entry/%62\(token.dropFirst())"
        ]
        for string in malformed {
            #expect(SharedEntryLink(url: try #require(URL(string: string))) == nil)
        }
        #expect(SharedEntryLink(token: token.uppercased()) == nil)
        #expect(SharedEntryLink(token: String(token.dropFirst())) == nil)
    }

    @Test("A locked link has no content identity")
    func lockedLink() throws {
        let response = try JSONDecoder().decode(SharedEntryLinkResolution.self, from: Data(#"{"state":"locked"}"#.utf8))
        #expect(response.state == .locked)
        #expect(response.entry_id == nil)
    }

    @Test("The byline distinguishes the original author, current sharer and retired commenter")
    func sharedBylines() {
        #expect(SharedEntryAttribution(author: "Avery", sharer: "Blake", deleted_by: nil).byline == "By Avery · Shared by Blake")
        #expect(SharedEntryAttribution(author: "Avery", sharer: nil, deleted_by: nil).byline == "By Avery")
        #expect(SharedEntryAttribution(author: "Deleted account", sharer: nil, deleted_by: "Deleted account").byline == "By Deleted account")
    }

    @Test("Notification state changes both the glyph and the accessibility label")
    func notificationBell() {
        #expect(NotificationBell.standard.asset == "notification-01")
        #expect(NotificationBell.standard.label == "Notifications")
        #expect(NotificationBell.unread.asset == "bell-dot")
        #expect(NotificationBell.unread.label == "Notifications, unread")
    }

    @Test("Composer options follow the established labels, icons and spacing")
    func composerOptions() {
        #expect(ComposerOption.allCases.map(\.title) == ["Rich text", "Files", "Photos", "Camera"])
        #expect(ComposerOption.allCases.map(\.icon) == ["file-02", "folder-01", "image-03", "camera-01"])
        #expect(ComposerOption.gap == 12)
    }
}

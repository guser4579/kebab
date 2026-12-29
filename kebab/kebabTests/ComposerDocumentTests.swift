import UniformTypeIdentifiers
import Foundation
import Testing
@testable import kebab

struct ComposerDocumentTests {
    private func caret(_ at: Int) -> NSRange { NSRange(location: at, length: 0) }

    @Test("Repeated block toggles and list changes keep the selected text")
    func blockToggles() {
        var draft = ComposerDocument("Pack water\nLeave by six")
        let firstLine = caret(4)
        draft.toggleList(.bullet, at: firstLine)
        #expect(draft.content == "- Pack water\nLeave by six")
        draft.toggleList(.numbered, at: firstLine)
        #expect(draft.content == "1. Pack water\nLeave by six")
        draft.toggleList(.checklist, at: firstLine)
        #expect(draft.content == "- [ ] Pack water\nLeave by six")
        draft.toggleList(.checklist, at: firstLine)
        #expect(draft.content == "Pack water\nLeave by six")
    }

    @Test("Return continues lists and exits on an empty item", arguments: [
        ("- Item", "- Item\n- "),
        ("4. Item", "4. Item\n5. "),
        ("- [x] Item", "- [x] Item\n- [ ] ")
    ])
    func continueThenExit(original: String, continued: String) {
        var draft = ComposerDocument(original)
        #expect(draft.insertReturn(at: caret(4)) == 5)
        #expect(draft.content == continued)
        #expect(draft.insertReturn(at: caret(5)) == 5)
        #expect(draft.content == original + "\n")
    }

    @Test("An empty, saved checklist keeps its block without counting as written content")
    func emptySavedChecklist() {
        let draft = ComposerDocument("- [ ] ")
        #expect(!draft.hasText)
        #expect(draft.lines.first?.kind == .checklist(checked: false))
        #expect(ComposerDocument(draft.content) == draft)
    }

    @Test("An empty first item can end a list without shifting later lines")
    func emptyItemInMiddle() {
        var draft = ComposerDocument("Before\n- [ ] \nAfter")
        #expect(draft.insertReturn(at: caret(7)) == 7)
        #expect(draft.content == "Before\n\nAfter")
    }

    @Test("Overlapping and mid-word formats round-trip without exposing marker text")
    func selectedInlineStyles() {
        let original = "somewhere 🌻"
        var draft = ComposerDocument(original)
        let bold = NSRange(location: 2, length: 5)
        let italic = NSRange(location: 5, length: 6)
        draft.toggleInline(.bold, at: bold)
        draft.toggleInline(.italic, at: italic)
        #expect(draft.activeFormats(bold).bold)
        #expect(draft.activeFormats(italic).italic)
        let stored = draft.content
        #expect(Markup.plainText(stored) == original)
        #expect(Markup.document(stored).hasInlineStyles)
        #expect(ComposerDocument(stored) == draft)
        draft.toggleInline(.bold, at: bold)
        #expect(!draft.activeFormats(bold).bold)
        #expect(draft.activeFormats(italic).italic)
        draft.toggleInline(.italic, at: italic)
        draft.toggleInline(.italic, at: caret(4))
        #expect(draft.content == original)
    }

    @Test("Manual text stays literal and encoded text uses the existing list lines")
    func literalParagraph() {
        var draft = ComposerDocument()
        draft.replace(caret(0), with: "- A **literal** title")
        #expect(draft.lines[0].kind == nil)
        #expect(ComposerDocument(draft.content) == draft)
        #expect(Markup.plainText(draft.content) == "- A **literal** title")
        draft.toggleList(.checklist, at: caret(0))
        draft.toggleCheckbox(at: 0)
        #expect(draft.content.hasPrefix("- [x] "))
        #expect(Checklist.hasChecklist(draft.content))
        #expect(ComposerDocument(Checklist.toggling(draft.content, lineIndex: 0)).lines[0].kind
                == .checklist(checked: false))
    }

    @Test("A pasted rich selection uses existing inline markup across lines")
    func styledPaste() {
        var document = ComposerDocument("Before after")
        document.replace(NSRange(location: 7, length: 0), with: "bold\nitalic ",
                         styles: Array(repeating: .bold, count: 5) + Array(repeating: .italic, count: 7))

        #expect(document.text == "Before bold\nitalic after")
        #expect(document.lines[0].styles.suffix(4).allSatisfy { $0 == .bold })
        #expect(document.lines[1].styles.prefix(7).allSatisfy { $0 == .italic })
        #expect(ComposerDocument(document.content) == document)
    }

    @Test("A staged URL survives as one unchanged body paragraph")
    func stageLinkInDiscussionBody() throws {
        let raw = "https://example.org/Note?a=UPPER%2FCase#original"
        let url = try #require(PastedLink.from(string: raw))
        let text = "**A note**"
        let saved = PastedLink.appending(url, to: text)
        #expect(saved == text + "\n\n" + raw)
        let punctuation = try #require(PastedLink.from(string: "https://example.org/~a~~b~~c?x=1"))
        #expect(Markup.plainText(PastedLink.appending(punctuation, to: "")) == punctuation.absoluteString)
        #expect(PastedLink.appending(url, to: saved) == saved)
        #expect(PastedLink.from(string: "Notes: " + raw) == nil)
        #expect(PastedLink.from(string: "https://user:pass@example.org") == nil)
    }

    @Test("Clipboard attachments prefer an actual image without treating rich text as a file")
    func pasteRepresentations() {
        #expect(ComposerPasteItem.attachmentType(in: ["public.url", "public.png"]) == .png)
        #expect(ComposerPasteItem.attachmentType(in: ["com.adobe.pdf"]) == .pdf)
        #expect(ComposerPasteItem.attachmentType(in: ["public.rtf", "public.plain-text", "public.html"]) == nil)
    }

    @Test("Rich reply drafts restore per owner and thread and clear after acceptance")
    func persistedDraft() throws {
        let suite = "composer-test-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let owner = UUID()
        let parent = UUID()
        let key = ComposerReplyDraft.key(owner: owner, parent: parent)
        var draft = ComposerDocument("- [ ] Plane ticket")
        draft.toggleCheckbox(at: 0)
        draft.toggleInline(.italic, at: NSRange(location: 1, length: 3))
        ComposerReplyDraft.save(draft.content, key: key, defaults: defaults)
        let reloaded = ComposerDocument(ComposerReplyDraft.read(key: key, defaults: defaults))
        #expect(reloaded == draft)
        #expect(ComposerReplyDraft.read(key: ComposerReplyDraft.key(owner: UUID(), parent: parent), defaults: defaults).isEmpty)
        ComposerReplyDraft.save("", key: key, defaults: defaults)
        #expect(ComposerReplyDraft.read(key: key, defaults: defaults).isEmpty)
    }


}

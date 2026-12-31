import SwiftUI
import Testing
import UIKit
@testable import kebab

@Suite("Composer presentation")
@MainActor
struct ComposerPresentationTests {
    @Test("The compact Send action follows draft readiness", arguments: [
        (false, false, false, false, false),
        (true, false, false, true, true),
        (false, true, false, true, true),
        (false, true, true, false, false),
        (true, true, true, true, false)
    ])
    func sendVisibility(_ hasText: Bool, _ hasAttachment: Bool, _ isPreparing: Bool, _ visible: Bool, _ enabled: Bool) {
        let state = ComposerSendState(hasText: hasText, hasAttachment: hasAttachment, isPreparing: isPreparing)
        #expect(state.isVisible == visible)
        #expect(state.isEnabled == enabled)
    }

    @Test("A sizing request during text storage notification waits for stable layout")
    func reentrantMeasurement() async throws {
        let view = ComposerDocumentTextView()
        view.frame = CGRect(x: 0, y: 0, width: 240, height: 48)
        view.font = .systemFont(ofSize: 26)
        let storage = view.textStorage
        let observer = NotificationCenter.default.addObserver(
            forName: NSTextStorage.didProcessEditingNotification, object: storage, queue: nil
        ) { [weak view] _ in
            MainActor.assumeIsolated {
                guard let view else { return }
                #expect(view.measuredTextHeight(width: 205) == nil)
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let initial = try #require(view.measuredTextHeight(width: 240))
        storage.beginEditing()
        storage.append(NSAttributedString(string: String(repeating: "A long line of text ", count: 16),
                                          attributes: [.font: UIFont.systemFont(ofSize: 26)]))
        #expect(view.measuredTextHeight(width: 205) == nil)
        #expect(view.measuredTextHeight(width: 240) == nil)
        storage.endEditing()
        await Task.yield()
        let expanded = try #require(view.measuredTextHeight(width: 205))
        #expect(expanded > initial)
        #expect(view.text.count == storage.length)
    }

    @Test("Reflow preserves the selected text and interactive checklist state")
    func editorReflow() {
        let view = ComposerDocumentTextView()
        let editor = ComposerDocumentEditor(content: "- [x] Bring water\n**Second** line")
        editor.connect(to: view)
        let selected = NSRange(location: 6, length: 5)
        view.selectedRange = selected
        editor.perform(.inline(.italic))
        let formatted = editor.content
        for width in [280.0, 340.0, 280.0] {
            view.frame.size = CGSize(width: width, height: 180)
            view.layoutIfNeeded()
            editor.adopt(formatted)
            #expect(view.selectedRange == selected)
            #expect(editor.document.lines[0].kind == .checklist(checked: true))
        }
    }

    @Test("The editor keeps a selection while a control changes its style twice")
    func inlineSelection() {
        let view = ComposerDocumentTextView()
        let editor = ComposerDocumentEditor(content: "Shared entry")
        editor.connect(to: view)
        let selection = NSRange(location: 2, length: 3)
        view.selectedRange = selection
        editor.perform(.inline(.bold))
        #expect(view.selectedRange == selection)
        #expect(editor.document.activeFormats(selection).bold)
        editor.perform(.inline(.bold))
        #expect(view.selectedRange == selection)
        #expect(editor.content == "Shared entry")
    }
}

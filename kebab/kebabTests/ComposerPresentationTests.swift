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

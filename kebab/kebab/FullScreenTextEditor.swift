import SwiftUI
import UIKit

/// Editing a posted body uses the same document and text input as capture.
struct FullScreenTextEditor: View {
    @Binding var text: String
    @Binding var focused: Bool
    @Binding var requestsFocus: Bool
    var selection: ComposerSelection? = nil
    var pasteImporter: ComposerAttachmentImport? = nil
    var onPasteLink: ((URL) -> Void)? = nil
    var focusOnOpen = true
    @ObservedObject var formatting: FormattingBarModel

    var body: some View {
        GrowingTextView(text: $text, isFocused: $focused, requestFocus: $requestsFocus,
                        maxHeight: .greatestFiniteMagnitude, isRoomy: true, formatting: formatting,
                        accessibilityID: "full-screen-text-editor", selection: selection, leadingInset: 0, trailingInset: 0, onUserEdit: {},
                        pasteImporter: pasteImporter, onPasteLink: onPasteLink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onAppear { requestsFocus = focusOnOpen }
    }
}

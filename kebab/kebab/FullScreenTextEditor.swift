import SwiftUI

/// Editing a posted body uses the same document and text input as capture.
struct FullScreenTextEditor: View {
    @Binding var text: String
    @State private var focused = false
    @State private var requestsFocus = true
    @StateObject private var formatting = FormattingBarModel()

    var body: some View {
        VStack(spacing: Style.Spacing.x2) {
            GrowingTextView(text: $text, isFocused: $focused, requestFocus: $requestsFocus,
                            maxHeight: .greatestFiniteMagnitude, isRoomy: true, formatting: formatting,
                            leadingInset: 0, trailingInset: 0, onUserEdit: {})
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if focused { FormattingBar(model: formatting) }
        }
    }
}

import SwiftUI
import UIKit

// MARK: - GrowingTextView (UITextView-backed)

struct GrowingTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var isFocused: Bool
    /// External focus request (returning from full-screen) — consumed once honored.
    @Binding var requestFocus: Bool
    let maxHeight: CGFloat
    /// One truncated line: a draft resting collapsed.
    var isSingleLine = false
    var isRoomy = false
    var formatting: FormattingBarModel? = nil
    var showsDocumentFormatting = true
    var accessibilityID = "composer-editor"
    var selection: ComposerSelection? = nil
    /// Horizontal text insets vary by composer layout: tighter next to the
    /// inline + button, roomier when text owns the full row.
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    var onFocus: (() -> Void)?
    let onUserEdit: () -> Void
    /// Routes pasted images into the attachment pipeline (root composer only).
    var onPasteImages: (([UIImage]) -> Void)?
    /// Routes a pasted bare URL into the staged-link attachment.
    var onPasteLink: ((URL) -> Void)?

    // Asymmetric by one point: Inter's ascent/descent split rides ~1pt
    // higher in its line box than the faces these insets were tuned for,
    // so the extra top point re-centers glyphs against the trailing
    // controls without changing the composer's overall height.
    private let textInsetTop: CGFloat    = 14
    private let textInsetBottom: CGFloat = 12
    private let minHeight = Style.Layout.composerSingleLineHeight

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ComposerDocumentTextView {
        let textView = ComposerDocumentTextView()
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.textContainerInset = UIEdgeInsets(
            top: textInsetTop, left: leadingInset,
            bottom: textInsetBottom, right: trailingInset
        )
        textView.textContainer.lineFragmentPadding  = 0
        textView.textContainer.widthTracksTextView  = true
        textView.textContainer.lineBreakMode        = .byWordWrapping
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textView.font      = Style.Typography.faceUIFont(16)
        textView.textColor = Style.Color.primaryTextUIColor
        textView.delegate  = context.coordinator
        textView.onPasteImages = onPasteImages
        textView.onPasteLink = onPasteLink
        textView.accessibilityLabel = "Draft"
        textView.accessibilityIdentifier = accessibilityID
        textView.keyboardDismissMode = .interactive
        context.coordinator.editor.showsFormatting = showsDocumentFormatting
        context.coordinator.editor.connect(to: textView)
        return textView
    }

    func updateUIView(_ textView: ComposerDocumentTextView, context: Context) {
        context.coordinator.parent = self
        textView.onPasteImages = onPasteImages
        textView.onPasteLink = onPasteLink
        context.coordinator.editor.adopt(text)
        if textView.textContainerInset.left != leadingInset
            || textView.textContainerInset.right != trailingInset {
            var inset = textView.textContainerInset
            inset.left = leadingInset
            inset.right = trailingInset
            textView.textContainerInset = inset
            textView.setNeedsLayout()
        }
        let maximumLines = isSingleLine ? 1 : 0
        if textView.textContainer.maximumNumberOfLines != maximumLines {
            textView.textContainer.maximumNumberOfLines = maximumLines
            textView.textContainer.lineBreakMode = isSingleLine ? .byTruncatingTail : .byWordWrapping
        }
        if requestFocus {
            DispatchQueue.main.async {
                guard textView.window != nil else { return }
                let saved = self.selection?.range
                if !textView.isFirstResponder { textView.becomeFirstResponder() }
                if let saved, saved.location != NSNotFound {
                    let count = (textView.text as NSString).length
                    let start = min(saved.location, count)
                    textView.selectedRange = NSRange(location: start, length: min(saved.length, count - start))
                }
                self.requestFocus = false
            }
        }
    }

    // MARK: sizeThatFits — one-way sizing

    // SwiftUI calls this during every layout pass to determine the view's size.
    // Implementing it here removes the need for a separate @State contentHeight
    // and the async write/re-render loop that variable created. Size is computed
    // once per pass, SwiftUI sets the UITextView frame to exactly that value, and
    // there is no intermediate state where the frame is wrong relative to the text
    // content — which was the root cause of cursor/viewport jumping.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: ComposerDocumentTextView,
        context: Context
    ) -> CGSize? {
        // Resolve a concrete width. If the proposal is nil or infinite (e.g.
        // inside a ScrollView), fall back to the current bounds. If neither
        // is available yet, defer this pass and let SwiftUI try again after
        // the first layout establishes real bounds.
        let width: CGFloat
        if let w = proposal.width, w > 0, w < .infinity {
            width = w
        } else if uiView.bounds.width > 0 {
            width = uiView.bounds.width
        } else {
            return nil
        }

        let fittedHeight = uiView.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude)
        ).height

        let available = proposal.height.flatMap { $0.isFinite && $0 > minHeight ? $0 : nil }
        let heightLimit = isRoomy
            ? min(maxHeight, available ?? max(minHeight, fittedHeight))
            : maxHeight
        let shouldScroll = !isSingleLine && fittedHeight > heightLimit
        if uiView.isScrollEnabled != shouldScroll {
            if !shouldScroll {
                // Clear any accumulated scroll position before disabling scroll
                // so content is anchored at the top in non-scrolling mode.
                uiView.contentOffset = .zero
            }
            uiView.isScrollEnabled = shouldScroll
        }

        let height = isRoomy ? heightLimit : min(heightLimit, max(minHeight, fittedHeight))
        return CGSize(width: width, height: height)
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: GrowingTextView
        let editor: ComposerDocumentEditor

        init(_ parent: GrowingTextView) {
            self.parent = parent
            editor = ComposerDocumentEditor(content: parent.text)
            super.init()
            editor.onChange = { [weak self] text in self?.parent.text = text }
            editor.onUserEdit = { [weak self] in self?.parent.onUserEdit() }
            editor.onSelection = { [weak self] active in
                if let model = self?.parent.formatting, model.active != active {
                    model.active = active
                }
            }
            parent.formatting?.perform = { [weak editor] action in editor?.perform(action) }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange,
                      replacementText text: String) -> Bool {
            editor.shouldChange(range, replacement: text)
        }

        func textViewDidChange(_ textView: UITextView) {
            editor.textDidChange()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            editor.selectionDidChange()
            if textView.isFirstResponder {
                parent.selection?.range = textView.selectedRange
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused = true
            parent.onFocus?()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            editor.textDidChange()
            parent.isFocused = false
        }
    }
}

// A keyboard hand-off keeps the visible UTF-16 selection in both editors.
@MainActor
final class ComposerSelection {
    var range = NSRange(location: NSNotFound, length: 0)
    var returnsToKeyboard = false
    private var orderKey: String?
    private(set) var attachmentOrder: [UUID] = []

    func configureAttachments(owner: UUID?, scope: String? = nil) {
        let key = owner.map { "composer.attachment-order.\($0).\(scope ?? "feed")" }
        guard key != orderKey else { return }
        orderKey = key
        attachmentOrder = key.flatMap { UserDefaults.standard.stringArray(forKey: $0) }?
            .compactMap(UUID.init(uuidString:)) ?? []
    }

    func recordAttachment(_ id: UUID?) {
        guard let id else { return }
        attachmentOrder.append(id)
        if let orderKey { UserDefaults.standard.set(attachmentOrder.map(\.uuidString), forKey: orderKey) }
    }

    func reset() {
        range = NSRange(location: NSNotFound, length: 0)
        returnsToKeyboard = false
        attachmentOrder = []
        if let orderKey { UserDefaults.standard.removeObject(forKey: orderKey) }
    }

    enum Attachment: Identifiable {
        case photo(ComposerPhotoDraft.Slot)
        case file(ComposerFile)

        var id: UUID {
            switch self {
            case .photo(let photo): photo.id
            case .file(let file): file.id
            }
        }
    }

    func orderedAttachments(photos: [ComposerPhotoDraft.Slot], files: [ComposerFile]) -> [Attachment] {
        let all = photos.map(Attachment.photo) + files.map(Attachment.file)
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let ordered = Set(attachmentOrder)
        return attachmentOrder.compactMap { byID[$0] } + all.filter { !ordered.contains($0.id) }
    }
}

struct ComposerView: View {
    @Binding var text: String
    let maxHeight: CGFloat
    var placeholder = "Make an entry"
    var allowsAttachments = false
    var showsControls = true
    @ObservedObject var photoDraft: ComposerPhotoDraft
    @ObservedObject private var observedFiles: ComposerFileStager
    @Binding var attachedLink: URL?
    @Binding var requestFocus: Bool
    var sendLabel = "Send entry"
    let onSent: (String) -> Bool
    var onFocus: (() -> Void)?
    var selection: ComposerSelection? = nil
    var onExpand: ((Bool) -> Void)? = nil
    var onOpenAttachments: ((Bool) -> Void)? = nil

    @State private var focused = false
    @StateObject private var voice = VoiceTranscriber()

    init(text: Binding<String>, maxHeight: CGFloat, placeholder: String = "Make an entry",
         allowsAttachments: Bool = false, showsControls: Bool = true, photoDraft: ComposerPhotoDraft? = nil,
         attachedLink: Binding<URL?> = .constant(nil), requestFocus: Binding<Bool> = .constant(false),
         sendLabel: String = "Send entry",
         onSent: @escaping (String) -> Bool, onFocus: (() -> Void)? = nil,
         fileStager: ComposerFileStager? = nil, selection: ComposerSelection? = nil,
         onExpand: ((Bool) -> Void)? = nil, onOpenAttachments: ((Bool) -> Void)? = nil) {
        _text = text
        self.maxHeight = maxHeight
        self.placeholder = placeholder
        self.allowsAttachments = allowsAttachments
        self.showsControls = showsControls
        self.photoDraft = photoDraft ?? .idle
        self.observedFiles = fileStager ?? .idle
        _attachedLink = attachedLink
        _requestFocus = requestFocus
        self.sendLabel = sendLabel
        self.onSent = onSent
        self.onFocus = onFocus
        self.selection = selection
        self.onExpand = onExpand
        self.onOpenAttachments = onOpenAttachments
    }

    private var hasText: Bool { ComposerDocument(text).hasText }
    private var canSend: Bool {
        guard !photoDraft.blocksSend, !observedFiles.isStaging else { return false }
        return hasText || !photoDraft.slots.isEmpty || attachedLink != nil || !observedFiles.files.isEmpty
    }

    var body: some View {
        if showsControls {
            HStack(alignment: .center, spacing: 0) {
                if onOpenAttachments != nil {
                    Button {
                        voice.stop()
                        onOpenAttachments?(focused)
                    } label: {
                        Image(systemName: "plus").font(.system(size: 17, weight: .medium))
                            .frame(width: 44, height: 52)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Style.Color.secondary)
                    .accessibilityLabel("Attachments")
                    .accessibilityIdentifier("composer-options-toggle")
                }
                ZStack(alignment: .leading) {
                    if text.isEmpty && !focused {
                        Text(placeholder)
                            .font(Style.Typography.composerPlaceholder())
                            .foregroundStyle(Style.Color.secondary)
                            .lineLimit(1)
                            .padding(.leading, onOpenAttachments == nil ? 16 : 4)
                            .allowsHitTesting(false)
                    }
                    GrowingTextView(text: $text, isFocused: $focused, requestFocus: $requestFocus,
                                    maxHeight: max(52, min(maxHeight, 104)), isSingleLine: !focused,
                                    showsDocumentFormatting: false, selection: selection,
                                    leadingInset: onOpenAttachments == nil ? 16 : 4, trailingInset: 0,
                                    onFocus: onFocus, onUserEdit: voice.stop,
                                    onPasteLink: allowsAttachments ? { attachedLink = $0 } : nil)
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .trailing, spacing: 0) {
                    if hasText && onExpand != nil {
                        Button {
                            voice.stop()
                            onExpand?(focused)
                        } label: {
                            Icon("composer-corner-expand", glyphSize: Style.Icon.glyphSmall)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Style.Color.secondary)
                        .accessibilityLabel("Expand composer")
                    }
                    HStack(spacing: 0) {
                        micButton
                        sendButton
                    }
                    .frame(height: hasText ? 44 : 52)
                }
            }
            .padding(.trailing, 4)
            .background {
                Color.clear.kebabGlass(in: RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius))
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("composer-capsule")
            .padding(.horizontal, Style.Spacing.x4)
            .padding(.bottom, focused ? Style.Spacing.x2 : 0)
            .onDisappear { voice.stop() }
            .alert("Allow microphone access", isPresented: $voice.permissionDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("To dictate entries, allow microphone and speech recognition access in Settings.")
            }
            .alert("Dictation unavailable", isPresented: $voice.startFailed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var micButton: some View {
        Button {
            if voice.isActive { voice.stop() }
            else {
                let baseline = text.trimmingCharacters(in: .whitespacesAndNewlines)
                voice.start { transcript in text = baseline.isEmpty ? transcript : baseline + " " + transcript }
            }
        } label: {
            Image(systemName: voice.isRecording ? "waveform" : "mic")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(voice.isRecording ? Style.Color.destructive : Style.Color.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isActive ? "Stop dictation" : "Start dictation")
    }

    private var sendButton: some View {
        Button(action: sendIfNeeded) {
            Circle()
                .fill(canSend ? Style.Color.composerSend : Style.Color.secondary.opacity(0.2))
                .frame(width: Style.Layout.actionButtonSize, height: Style.Layout.actionButtonSize)
                .overlay {
                    Icon("arrow-up").foregroundStyle(canSend ? Style.Color.composerSendForeground : Style.Color.secondary)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sendLabel)
        .disabled(!canSend)
    }

    func sendIfNeeded() {
        voice.stop()
        guard canSend, onSent(text) else { return }
        selection?.reset()
        text = ""
    }
}

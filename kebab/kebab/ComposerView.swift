import SwiftUI
import UIKit

// MARK: - GrowingTextView (UITextView-backed)

struct GrowingTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var isFocused: Bool
    /// External focus request (returning from full-screen) — consumed once honored.
    @Binding var requestFocus: Bool
    let maxHeight: CGFloat
    var isRoomy = false
    var compactOpticalAdjustment: CGFloat = 0
    var compactMinimumHeight = Style.Icon.actionHit
    var formatting: FormattingBarModel? = nil
    var showsDocumentFormatting = true
    var accessibilityID = "composer-editor"
    var accessibilityLabel = "Draft"
    var selection: ComposerSelection? = nil
    /// Horizontal text insets vary by composer layout: tighter next to the
    /// inline + button, roomier when text owns the full row.
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    var onFocus: (() -> Void)?
    let onUserEdit: () -> Void
    var pasteImporter: ComposerAttachmentImport?
    /// Routes a pasted bare URL into the staged-link attachment.
    var onPasteLink: ((URL) -> Void)?

    private var textInsets: UIEdgeInsets {
        UIEdgeInsets(top: isRoomy ? 14 : 12 - compactOpticalAdjustment,
                     left: leadingInset,
                     bottom: isRoomy ? 12 : 10 + compactOpticalAdjustment,
                     right: trailingInset)
    }
    private var minHeight: CGFloat { isRoomy ? Style.Layout.composerSingleLineHeight : compactMinimumHeight }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ComposerDocumentTextView {
        let textView = ComposerDocumentTextView()
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.textContainerInset = textInsets
        textView.textContainer.lineFragmentPadding  = 0
        textView.textContainer.widthTracksTextView  = true
        textView.textContainer.lineBreakMode        = .byWordWrapping
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textView.font      = Style.Typography.faceUIFont(16, compatibleWith: textView.traitCollection)
        textView.textColor = Style.Color.primaryTextUIColor
        textView.delegate  = context.coordinator
        textView.onWindowAttached = { [weak textView, weak coordinator = context.coordinator] in
            if let textView { coordinator?.requestFocus(for: textView) }
        }
        textView.pasteImporter = pasteImporter
        textView.onPasteLink = onPasteLink
        textView.accessibilityLabel = accessibilityLabel
        textView.accessibilityIdentifier = accessibilityID
        textView.keyboardDismissMode = isRoomy ? .interactive : .none
        context.coordinator.editor.showsFormatting = showsDocumentFormatting
        context.coordinator.editor.connect(to: textView)
        return textView
    }

    func updateUIView(_ textView: ComposerDocumentTextView, context: Context) {
        context.coordinator.parent = self
        textView.pasteImporter = pasteImporter
        textView.onPasteLink = onPasteLink
        context.coordinator.editor.adopt(text)
        if textView.textContainerInset != textInsets {
            textView.textContainerInset = textInsets
            textView.setNeedsLayout()
        }
        context.coordinator.requestFocus(for: textView)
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

        guard let fittedHeight = uiView.measuredTextHeight(width: width) else {
            // Keep the last frame and scroll mode through a reentrant edit.
            return CGSize(width: width, height: uiView.bounds.height > 0 ? uiView.bounds.height : minHeight)
        }

        let available = proposal.height.flatMap { $0.isFinite && $0 > minHeight ? $0 : nil }
        let heightLimit = isRoomy
            ? min(maxHeight, available ?? max(minHeight, fittedHeight))
            : maxHeight
        let shouldScroll = fittedHeight > heightLimit
        if uiView.isScrollEnabled != shouldScroll {
            uiView.isScrollEnabled = shouldScroll
            if !shouldScroll {
                uiView.contentOffset = .zero
            } else if uiView.isFirstResponder {
                // The first line that reaches the cap was typed while the view
                // was still growing. Reveal its caret after the new frame lands.
                DispatchQueue.main.async { [weak uiView] in
                    guard let uiView, uiView.isScrollEnabled, uiView.isFirstResponder else { return }
                    uiView.scrollRangeToVisible(uiView.selectedRange)
                }
            }
        }

        let height = isRoomy ? heightLimit : min(heightLimit, max(minHeight, fittedHeight))
        return CGSize(width: width, height: height)
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: GrowingTextView
        let editor: ComposerDocumentEditor
        private var focusTask: Task<Void, Never>?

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

        func requestFocus(for textView: ComposerDocumentTextView) {
            guard parent.requestFocus, textView.window != nil, focusTask == nil else { return }
            let saved = parent.selection?.range
            focusTask = Task { @MainActor [weak self, weak textView] in
                defer { self?.focusTask = nil }
                // A bottom-up overlay can enter the window before UIKit finishes
                // dismissing the action menu or attachment picker beneath it.
                for attempt in 0..<6 {
                    if attempt > 0 { try? await Task.sleep(for: .milliseconds(60)) }
                    guard let self, let textView, !Task.isCancelled,
                          self.parent.requestFocus, textView.window != nil else { return }
                    guard textView.isFirstResponder || textView.becomeFirstResponder() else { continue }
                    if let saved, saved.location != NSNotFound {
                        let count = (textView.text as NSString).length
                        let start = min(saved.location, count)
                        textView.selectedRange = NSRange(location: start, length: min(saved.length, count - start))
                        if textView.isScrollEnabled { textView.scrollRangeToVisible(textView.selectedRange) }
                    }
                    self.parent.requestFocus = false
                    return
                }
            }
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

nonisolated struct ComposerSendState {
    let hasText: Bool
    let hasAttachment: Bool
    let isPreparing: Bool

    var isVisible: Bool { hasText || (hasAttachment && !isPreparing) }
    var isEnabled: Bool { isVisible && !isPreparing }
}

struct ComposerView: View {
    @Binding var text: String
    let maxHeight: CGFloat
    var placeholder = "Make an entry"
    var stagesPastedLinks = false
    var showsControls = true
    private let confinesMaterialToCapsule: Bool
    @ObservedObject var photoDraft: ComposerPhotoDraft
    @ObservedObject private var files: ComposerFileStager
    @Binding var attachedLink: URL?
    @Binding var requestFocus: Bool
    var sendLabel = "Send entry"
    let onSent: (String) -> Bool
    var onFocus: (() -> Void)?
    private struct DraftActivity: Equatable {
        let focused: Bool
        let hasContent: Bool
    }
    private let draftActivity: ((Bool, Bool) -> Void)?
    private let onInteraction: (() -> Void)?
    var selection: ComposerSelection?
    var onOpenRichText: ((Bool) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.partialSheets) private var partialSheets
    @ScaledMetric(relativeTo: .body) private var terminalHeight: CGFloat = 132
    @ScaledMetric(relativeTo: .body) private var bodyPointSize: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var accessoryGlyphSize: CGFloat = 17
    @ScaledMetric(relativeTo: .body) private var sendGlyphSize = Style.Icon.glyph
    // SwiftUI's Inter Medium placeholder and TextKit's Inter Regular ink
    // sit on opposite sides of the row center at the same font size.
    @ScaledMetric(relativeTo: .body) private var opticalLineAdjustment: CGFloat = 0.5
    @State private var focused = false
    @State private var showsOptions = false
    @State private var attachmentRequest: ComposerAttachmentRequest?
    @State private var returnsFromPickerToKeyboard = false
    @State private var attachmentNotice: String?
    @StateObject private var voice = VoiceTranscriber()

    init(text: Binding<String>, maxHeight: CGFloat, placeholder: String = "Make an entry",
         stagesPastedLinks: Bool = false, showsControls: Bool = true, confinesMaterialToCapsule: Bool = false,
         photoDraft: ComposerPhotoDraft? = nil,
         attachedLink: Binding<URL?> = .constant(nil), requestFocus: Binding<Bool> = .constant(false),
         sendLabel: String = "Send entry",
         onSent: @escaping (String) -> Bool, draftActivity: ((Bool, Bool) -> Void)? = nil,
         onFocus: (() -> Void)? = nil,
         onInteraction: (() -> Void)? = nil, fileStager: ComposerFileStager? = nil, selection: ComposerSelection? = nil,
         onOpenRichText: ((Bool) -> Void)? = nil) {
        _text = text
        self.maxHeight = maxHeight
        self.placeholder = placeholder
        self.stagesPastedLinks = stagesPastedLinks
        self.showsControls = showsControls
        self.confinesMaterialToCapsule = confinesMaterialToCapsule
        self.photoDraft = photoDraft ?? .idle
        self.files = fileStager ?? .idle
        _attachedLink = attachedLink
        _requestFocus = requestFocus
        self.sendLabel = sendLabel
        self.onSent = onSent
        self.draftActivity = draftActivity
        self.onFocus = onFocus
        self.onInteraction = onInteraction
        self.selection = selection
        self.onOpenRichText = onOpenRichText
    }

    private var controlHeight: CGFloat {
        Style.Layout.composerControlHeight(
            bodyLineHeight: Style.Typography.unscaledFaceUIFont(bodyPointSize).lineHeight,
            defaultLineHeight: Style.Typography.unscaledFaceUIFont(16).lineHeight
        )
    }

    private var sendState: ComposerSendState {
        ComposerSendState(
            hasText: ComposerDocument(text).hasText,
            hasAttachment: !photoDraft.slots.isEmpty || attachedLink != nil || !files.files.isEmpty,
            isPreparing: photoDraft.blocksSend || files.isStaging
        )
    }

    private var attachmentImport: ComposerAttachmentImport {
        ComposerAttachmentImport(photos: photoDraft, files: files, selection: selection) { attachmentNotice = $0 }
    }

    var body: some View {
        if showsControls {
            let state = sendState
            VStack(alignment: .leading, spacing: 0) {
                photoPreviews
                if !files.files.isEmpty {
                    ComposerFileStrip(stager: files)
                        .padding(.horizontal, Style.Spacing.x3)
                        .padding(.top, Style.Spacing.x2)
                }
                if let attachedLink {
                    ComposerLinkChip(url: attachedLink) { self.attachedLink = nil }
                        .padding(.horizontal, Style.Spacing.x3)
                        .padding(.top, Style.Spacing.x2)
                }
                HStack(alignment: .bottom, spacing: 0) {
                    if onOpenRichText != nil { plusButton }
                    draftField
                    HStack(spacing: 0) {
                        micButton
                        if state.isVisible {
                            sendButton(enabled: state.isEnabled)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
                        }
                    }
                    .animation(reduceMotion ? nil : Style.Animation.composerState, value: state.isVisible)
                }
            }
            .padding(2)
            .background {
                let capsule = RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius)
                let glass = Color.clear.kebabGlass(in: capsule)
                if confinesMaterialToCapsule { glass.clipShape(capsule) }
                else { glass }
            }
            .anchorPreference(key: ComposerOptionsPreference.self, value: .bounds) { anchor in
                guard showsOptions else { return nil }
                return ComposerOptionsPresentation(anchor: anchor, offersRichText: true,
                    select: selectOption, dismiss: { showsOptions = false })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("composer-capsule")
            .onChange(of: DraftActivity(focused: focused,
                hasContent: !text.isEmpty || attachedLink != nil || !photoDraft.slots.isEmpty || !files.files.isEmpty),
                initial: true) { _, activity in
                draftActivity?(activity.focused, activity.hasContent)
            }
            .padding(.horizontal, Style.Spacing.x4)
            .padding(.bottom, focused ? Style.Spacing.x2 : 0)
            // The contextual sheet and keyboard own the bottom edge while open.
            // Keep the composer mounted so its draft and layout are retained.
            .opacity(partialSheets?.isPresented == true ? 0 : 1)
            .modifier(ComposerAttachmentPicker(request: $attachmentRequest, importer: attachmentImport, onDismiss: resumeAfterPicker))
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                showsOptions = false
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                showsOptions = false
            }
            .onDisappear {
                showsOptions = false
                voice.stop()
            }
            .alert("Attachments", isPresented: Binding(
                get: { attachmentNotice != nil },
                set: { if !$0 { attachmentNotice = nil } }
            )) {
                Button("OK", role: .cancel) { resumeAfterPicker() }
            } message: {
                Text(attachmentNotice ?? "")
            }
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
            } message: {
                Text("Speech recognition isn’t available right now. Try again in a moment.")
            }
        }
    }

    @ViewBuilder
    private var photoPreviews: some View {
        if !photoDraft.slots.isEmpty || photoDraft.restoreFailed {
            ComposerPreviewRow {
                if photoDraft.restoreFailed {
                    ComposerPhotoDraftRecovery(photos: photoDraft)
                }
                ForEach(Array(photoDraft.slots.enumerated()), id: \.element.id) { index, photo in
                    ComposerPhotoPreview(source: .draft(photo), number: index + 1,
                        remove: { photoDraft.remove(photo.id) },
                        retry: {
                            if !photoDraft.retry(photo.id) {
                                returnsFromPickerToKeyboard = focused
                                attachmentRequest = .replacePhoto(photo.id)
                            }
                        })
                }
            }
            .padding(.horizontal, Style.Spacing.x3)
            .padding(.top, Style.Spacing.x2)
        }
    }

    private var plusButton: some View {
        Button {
            onInteraction?()
            voice.stop()
            showsOptions.toggle()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: min(accessoryGlyphSize, Style.Icon.grid), weight: .medium))
                .frame(width: Style.Icon.actionHit, height: controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Style.Color.secondary)
        .accessibilityLabel("Composer options")
        .accessibilityValue(showsOptions ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("composer-options-toggle")
    }

    private var draftField: some View {
        let leading: CGFloat = onOpenRichText == nil ? Style.Spacing.x4 : Style.Spacing.base
        return ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(Style.Typography.composerPlaceholder())
                    .foregroundStyle(Style.Color.tertiary)
                    .lineLimit(1)
                    .padding(.leading, leading)
                    .padding(.top, 11)
                    .offset(y: opticalLineAdjustment)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            GrowingTextView(text: $text, isFocused: $focused, requestFocus: $requestFocus,
                            maxHeight: max(controlHeight, min(maxHeight, terminalHeight)),
                            compactOpticalAdjustment: opticalLineAdjustment,
                            compactMinimumHeight: controlHeight,
                            showsDocumentFormatting: false, accessibilityLabel: placeholder, selection: selection,
                            leadingInset: leading, trailingInset: Style.Spacing.base,
                            onFocus: onFocus, onUserEdit: voice.stop,
                            pasteImporter: attachmentImport, onPasteLink: stagesPastedLinks ? { attachedLink = $0 } : nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectOption(_ option: ComposerOption) {
        showsOptions = false
        if option == .richText {
            onOpenRichText?(focused)
        } else {
            returnsFromPickerToKeyboard = focused
            attachmentRequest = .option(option)
        }
    }

    private func resumeAfterPicker() {
        if returnsFromPickerToKeyboard { requestFocus = true }
        returnsFromPickerToKeyboard = false
    }

    private var micButton: some View {
        Button {
            onInteraction?()
            if voice.isActive { voice.stop() }
            else {
                let baseline = text.trimmingCharacters(in: .whitespacesAndNewlines)
                voice.start { transcript in text = baseline.isEmpty ? transcript : baseline + " " + transcript }
            }
        } label: {
            Image(systemName: voice.isRecording ? "waveform" : "mic")
                .font(.system(size: min(accessoryGlyphSize, Style.Icon.grid), weight: .medium))
                .foregroundStyle(voice.isRecording ? Style.Color.destructive : Style.Color.secondary)
                .frame(width: Style.Icon.actionHit, height: controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isActive ? "Stop dictation" : "Start dictation")
    }

    private func sendButton(enabled: Bool) -> some View {
        Button(action: sendIfNeeded) {
            Circle()
                .fill(enabled ? Style.Color.composerSend : Style.Color.disabledBackground)
                .frame(width: Style.Layout.actionButtonSize, height: Style.Layout.actionButtonSize)
                .overlay {
                    Icon("arrow-up", glyphSize: min(sendGlyphSize, Style.Icon.grid))
                        .foregroundStyle(enabled ? Style.Color.composerSendForeground : Style.Color.disabledForeground)
                }
                .frame(width: Style.Icon.actionHit, height: controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sendLabel)
        .disabled(!enabled)
    }

    func sendIfNeeded() {
        voice.stop()
        guard sendState.isEnabled, onSent(text) else { return }
        selection?.reset()
        text = ""
    }
}

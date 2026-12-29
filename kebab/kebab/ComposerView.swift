import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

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
    var formatting: FormattingBarModel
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
        textView.accessibilityIdentifier = "composer-editor"
        textView.keyboardDismissMode = .interactive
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
                if !textView.isFirstResponder {
                    textView.becomeFirstResponder()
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
            parent.formatting.perform = { [weak editor] action in editor?.perform(action) }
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

// MARK: - ComposerView

struct ComposerView: View {

    @Binding var text: String
    let maxHeight: CGFloat
    var placeholder: String = "Make an entry"
    /// Enables the "+" attach menu (main feed composer only — root entries).
    var allowsAttachments: Bool = false
    /// Settings removes the controls from the accessibility tree while the composer keeps its draft and dictation session.
    let showsControls: Bool
    @ObservedObject var photoDraft: ComposerPhotoDraft
    /// Link staged for the next send as a compact chip (pasted URL). Owned by
    /// the host — part of the same single draft as text and images.
    @Binding var attachedLink: URL?
    /// External focus request (e.g. returning from the full-screen composer);
    /// consumed once honored.
    @Binding var requestFocus: Bool
    @State private var localFocusRequest = false
    @Binding var expanded: Bool
    let sendLabel: String
    let onSent: (String) -> Bool
    var onFocus: (() -> Void)?
    var collections: [Collection]
    var collectionID: UUID?
    var onCollectionChange: ((UUID?) -> Void)?
    /// The draft's files. Nil where attachments don't apply.
    var fileStager: ComposerFileStager?
    /// Keeps the body current with the stager. An idle one stands in when
    /// `fileStager` is nil, since this wrapper can't hold an optional.
    @ObservedObject private var observedStager: ComposerFileStager

    init(
        text: Binding<String>,
        maxHeight: CGFloat,
        placeholder: String = "Make an entry",
        allowsAttachments: Bool = false,
        showsControls: Bool = true,
        photoDraft: ComposerPhotoDraft? = nil,
        attachedLink: Binding<URL?> = .constant(nil),
        requestFocus: Binding<Bool> = .constant(false),
        expanded: Binding<Bool>? = nil,
        sendLabel: String = "Send entry",
        onSent: @escaping (String) -> Bool,
        onFocus: (() -> Void)? = nil,
        collections: [Collection] = [],
        collectionID: UUID? = nil,
        onCollectionChange: ((UUID?) -> Void)? = nil,
        fileStager: ComposerFileStager? = nil
    ) {
        self._text = text
        self.maxHeight = maxHeight
        self.placeholder = placeholder
        self.allowsAttachments = allowsAttachments
        self.showsControls = showsControls
        self.photoDraft = photoDraft ?? .idle
        self._attachedLink = attachedLink
        self._requestFocus = requestFocus
        self._expanded = expanded ?? .constant(false)
        self.controlsExpansion = expanded != nil
        self.sendLabel = sendLabel
        self.onSent = onSent
        self.onFocus = onFocus
        self.collections = collections
        self.collectionID = collectionID
        self.onCollectionChange = onCollectionChange
        self.fileStager = fileStager
        self._observedStager = ObservedObject(wrappedValue: fileStager ?? .idle)
    }

    @State private var isFocused: Bool = false
    private let controlsExpansion: Bool
    @State private var localExpanded = false
    @State private var showsFormatting = false
    @StateObject private var formatting = FormattingBarModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var largeEditor: Bool { controlsExpansion ? expanded : localExpanded }

    private func setExpanded(_ value: Bool) {
        if controlsExpansion { expanded = value } else { localExpanded = value }
    }

    @State private var suppressLayoutAnimation = false
    @StateObject private var voice = VoiceTranscriber()
    // Attachment picker presentation
    @State private var showsAttachmentOptions = false
    @State private var isPhotosPickerPresented = false
    @State private var isCameraPresented = false
    @State private var isFileImporterPresented = false
    @State private var photoSelection: [PhotosPickerItem] = []

    @State private var pickerDraft: UUID?

    private var hasFiles: Bool {
        !observedStager.files.isEmpty
    }

    private var isPreparingAttachments: Bool {
        observedStager.isStaging || photoDraft.blocksSend
    }

    private var hasDraftText: Bool { ComposerDocument(text).hasText }

    private var hasContent: Bool {
        hasDraftText
            || !photoDraft.slots.isEmpty
            || hasFiles
            || attachedLink != nil
    }

    private let controlHitSize: CGFloat = 44
    private var rowEdgeInset: CGFloat {
        (Style.Layout.composerSingleLineHeight - controlHitSize) / 2
    }

    /// Focused (or holding a draft) ⇒ text owns its own region above a stable
    /// action row — five levels of accommodation, one composer, one draft.
    private var showsCollapsedDraft: Bool {
        !largeEditor && !isFocused && !voice.isRecording
    }

    private var isExpandedLayout: Bool {
        largeEditor || isFocused || (!text.isEmpty && !showsCollapsedDraft)
    }

    /// Leading text inset: tight next to the inline + button, roomy when the
    /// text owns the full row.
    private var textLeadingInset: CGFloat {
        if isExpandedLayout { return 16 }
        return allowsAttachments ? 8 : 16
    }

    private var textTrailingInset: CGFloat {
        isExpandedLayout ? 16 : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsControls {
                if largeEditor { expandedHeader }

                if attachedLink != nil || photoDraft.restoreFailed || !photoDraft.slots.isEmpty || hasFiles {
                    VStack(alignment: .leading, spacing: 8) {
                        if let url = attachedLink {
                            ComposerLinkChip(url: url) {
                                // Removing the link never touches written context.
                                attachedLink = nil
                            }
                        }
                        if photoDraft.restoreFailed || !photoDraft.slots.isEmpty {
                            ComposerThumbnailStrip(draft: photoDraft)
                        }
                        if let fileStager, hasFiles {
                            ComposerFileStrip(stager: fileStager)
                        }
                    }
                    .padding(.top, 10)
                    .padding(.horizontal, 12)
                }

                // The text view keeps this exact structural slot in every state —
                // only the controls around it move — so UIKit never rebuilds it
                // and focus/cursor survive layout transitions.
                HStack(spacing: 0) {
                    if !isExpandedLayout && allowsAttachments {
                        attachMenu
                    }
                    textArea
                    if !isExpandedLayout {
                        if allowsAttachments { pasteChip }
                        trailingActions
                    }
                }
                .padding(.horizontal, isExpandedLayout ? 0 : rowEdgeInset)

                if largeEditor, let onCollectionChange {
                    ComposerCollectionContext(collections: collections, selectedID: collectionID, onSelect: onCollectionChange)
                        .padding(.horizontal, Style.Spacing.x4)
                }

                if isExpandedLayout {
                    if showsFormatting, isFocused {
                        FormattingBar(model: formatting, compact: !largeEditor)
                            .padding(.horizontal, Style.Spacing.x2)
                    }
                    actionRow
                }
            }
        }
        // While a send is settling, strip EVERY animation reaching this
        // subtree — the composerState layout animation below, and ambient
        // transactions inherited from a host's withAnimation (the entry
        // path's post-capture strip insertion). Without this the send
        // button's frame rides whatever animation is in flight and visibly
        // flings through the composer's instant collapse.
        .transaction { transaction in
            if suppressLayoutAnimation {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .animation(
            suppressLayoutAnimation || reduceMotion ? nil : Style.Animation.composerState,
            value: isExpandedLayout
        )
        // Re-arm animations on the next genuine interaction, never on a
        // timer. (The previous DispatchQueue.main.async re-arm drained
        // BEFORE SwiftUI's commit, so the suppression flag was already false
        // when the send's render pass resolved — the guard was a no-op and
        // the fling shipped.) Accepted trade: the first blur-collapse after
        // a send lands instantly — it is part of the composer resetting —
        // and every transition after it animates normally.
        .onChange(of: isFocused) { _, focused in
            suppressLayoutAnimation = false
            showsAttachmentOptions = false
        }
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty {
                showsAttachmentOptions = false
                suppressLayoutAnimation = false
            }
        }
        // Liquid Glass capsule: feed content scrolls visibly behind the
        // composer. The subtle tint keeps placeholder/text contrast on the
        // dark theme without going opaque.
        .background {
            if largeEditor {
                RoundedRectangle(cornerRadius: 24)
                    .fill(Style.Color.background)
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Style.Color.separator, lineWidth: 1))
            } else {
                Color.clear.kebabGlass(in: RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("composer-capsule")
        .anchorPreference(key: ComposerOptionsPreference.self, value: .bounds) { anchor in
            guard showsAttachmentOptions, showsControls else { return nil }
            return ComposerOptionsPresentation(
                anchor: anchor, offersRichText: true,
                select: selectAttachment, dismiss: { showsAttachmentOptions = false }
            )
        }
        .padding(.horizontal, Style.Spacing.x4)
        .padding(.bottom, isFocused ? Style.Spacing.x3 : 0)
        .onChange(of: showsControls) { _, visible in
            if !visible { showsAttachmentOptions = false }
        }
        .onDisappear {
            showsAttachmentOptions = false
            voice.stop()
        }
        .alert("Allow microphone access", isPresented: $voice.permissionDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Not now", role: .cancel) { }
        } message: {
            Text("To dictate entries, allow microphone and speech recognition access in Settings.")
        }
        .alert("Dictation unavailable", isPresented: $voice.startFailed) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Speech recognition isn\u{2019}t available right now. Try again in a moment.")
        }
        .photosPicker(
            isPresented: $isPhotosPickerPresented,
            selection: $photoSelection,
            maxSelectionCount: max(1, ComposerPhotoDraft.limit - photoDraft.slots.count + FileLimits.maxFiles - (fileStager?.files.count ?? 0)),
            selectionBehavior: .ordered,
            matching: fileStager == nil ? .images : .any(of: [.images, .videos])
        )
        .onChange(of: photoSelection) { _, items in
            guard !items.isEmpty else { return }
            photoSelection = []
            guard pickerDraft == photoDraft.generation else { return }
            for item in items {
                if let fileStager, item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                    fileStager.add(pickedVideo: item)
                } else {
                    photoDraft.add {
                        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
                        return await PendingImage.staged(fromData: data)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraPicker { image in
                guard pickerDraft == photoDraft.generation else { return }
                photoDraft.add(images: [image])
            }
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: fileStager == nil ? [.image] : [.item],
            allowsMultipleSelection: true
        ) { result in
            guard pickerDraft == photoDraft.generation, case .success(let urls) = result else { return }
            // Images keep the image pipeline. Everything else is a file, which
            // the stager copies while its security scope is open.
            let images = urls.filter { url in
                guard fileStager != nil else { return true }
                return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
            }
            for url in urls where fileStager != nil && !images.contains(url) {
                fileStager?.add(importedFile: url)
            }
            // Read while the security scope is open; stage (decode/encode)
            // off-main afterwards.
            for url in images {
                photoDraft.add {
                    let data = await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return try? Data(contentsOf: url)
                    }.value
                    guard let data else { return nil }
                    return await PendingImage.staged(fromData: data)
                }
            }
        }
    }

    private var expandedEditorHeight: CGFloat {
        let attachmentHeight: CGFloat = attachedLink == nil && photoDraft.slots.isEmpty && !hasFiles ? 0 : 48
        return max(92, maxHeight - attachmentHeight)
    }

    // The editor owns the height and its text-container insets position the caret.
    private var textArea: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty && !isFocused {
                // One line always: a long collection name ellipsizes within
                // the text area's width, never wrapping or running under the
                // trailing controls.
                Text(placeholder)
                    .font(Style.Typography.composerPlaceholder())
                    .foregroundColor(Style.Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, textLeadingInset)
                    .padding(.trailing, Style.Spacing.x2)
            }
            GrowingTextView(
                text: $text,
                isFocused: $isFocused,
                requestFocus: Binding(
                    get: { requestFocus || localFocusRequest },
                    set: { requestFocus = $0; localFocusRequest = $0 }
                ),
                maxHeight: largeEditor ? expandedEditorHeight : maxHeight,
                isSingleLine: showsCollapsedDraft,
                isRoomy: largeEditor,
                formatting: formatting,
                leadingInset: textLeadingInset,
                trailingInset: textTrailingInset,
                onFocus: onFocus,
                onUserEdit: voice.stop,
                onPasteImages: allowsAttachments ? { appendPastedImages($0) } : nil,
                // Standard iOS paste of a bare URL converges on the same
                // staged-link attachment as the Paste affordance.
                onPasteLink: allowsAttachments ? { stageLink($0) } : nil
            )
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .frame(height: largeEditor ? expandedEditorHeight : nil)
    }

    private var expandedHeader: some View {
        HStack {
            sizeButton(collapse: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Style.Spacing.x2)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Style.Color.separator).frame(height: 1)
        }
    }

    private func sizeButton(collapse: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                setExpanded(!collapse)
            }
        } label: {
            Icon(collapse ? "composer-collapse" : "composer-expand", glyphSize: Style.Icon.glyphSmall)
                .foregroundStyle(Style.Color.secondary)
                .frame(width: controlHitSize, height: controlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(collapse ? "Collapse composer" : "Expand composer")
    }

    private var formattingButton: some View {
        Button {
            showsFormatting.toggle()
        } label: {
            Image(systemName: "textformat")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(showsFormatting ? Style.Color.primaryText : Style.Color.secondary)
                .frame(width: controlHitSize, height: controlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Text formatting")
        .accessibilityAddTraits(showsFormatting ? .isSelected : [])
    }

    // Stable bottom action row for the expanded layout: + at the leading
    // edge, voice and send trailing. The row never moves while the text
    // region above it grows.
    private var actionRow: some View {
        HStack(spacing: 0) {
            if allowsAttachments { attachMenu }
            if isFocused { formattingButton }
            Spacer(minLength: 0)
            if !largeEditor && isFocused && hasDraftText { sizeButton(collapse: false) }
            trailingActions
        }
        .padding(.horizontal, rowEdgeInset)
        // Keep the baseline row height while the larger targets extend into its insets.
        .frame(height: Style.Layout.actionButtonSize)
        .padding(.bottom, (Style.Layout.composerSingleLineHeight - Style.Layout.actionButtonSize) / 2)
    }

    @ViewBuilder
    private var trailingActions: some View {
        micButton
        sendButton
    }

    // MARK: - Clipboard paste affordance

    /// One-tap Paste in kebab's own chip language — the same capsule stroke,
    /// meta type, and secondary tone as the rest of the composer cluster.
    /// The tap is the first (and only) clipboard read; iOS may show its
    /// standard paste confirmation, which is accepted.
    private var pasteChip: some View {
        Button {
            pasteFromClipboard()
        } label: {
            Text("Paste")
                .font(Style.Typography.meta())
                .foregroundColor(Style.Color.secondary)
                .padding(.horizontal, Style.Spacing.x3)
                .frame(height: 28)
                .background(Capsule().stroke(Style.Color.separator, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Routes the clipboard into the pipelines that content already uses
    /// everywhere else: images join the attachment strip, a bare URL becomes
    /// the staged link chip, and plain text lands in the draft as ordinary
    /// editable text. The string form is the authority when present (same
    /// rule as the text views' paste overrides): a bare link stages the
    /// chip; prose — even prose containing a URL — pastes as text and is
    /// still parsed at send.
    private func pasteFromClipboard() {
        let pasteboard = UIPasteboard.general
        if pasteboard.hasImages, let images = pasteboard.images, !images.isEmpty {
            appendPastedImages(images)
            return
        }
        if let string = pasteboard.string, !string.isEmpty {
            if let url = PastedLink.from(string: string) {
                stageLink(url)
            } else {
                insertPastedText(string)
            }
            return
        }
        if let url = pasteboard.url {
            if let web = url.webDestination { stageLink(web) }
            else { insertPastedText(url.absoluteString) }
        }
    }

    private func insertPastedText(_ string: String) {
        guard !string.isEmpty else { return }
        voice.stop()
        text = text.isEmpty ? string : text + string
    }

    /// The single place a URL becomes a staged link, whichever route brought
    /// it here (Paste affordance or standard iOS paste).
    private func stageLink(_ url: URL) {
        attachedLink = url
    }

    /// Pasted images enter the exact same pipeline as picked ones.
    private func appendPastedImages(_ images: [UIImage]) {
        photoDraft.add(images: images)
    }

    private var attachMenu: some View {
        Button {
            showsAttachmentOptions.toggle()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(
                    photoDraft.slots.count >= ComposerPhotoDraft.limit && fileStager == nil
                        ? Style.Color.secondary.opacity(0.35)
                        : Style.Color.secondary
                )
                .frame(width: controlHitSize, height: controlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Composer options")
        .accessibilityValue(showsAttachmentOptions ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("composer-options-toggle")
    }

    private func selectAttachment(_ option: ComposerOption) {
        showsAttachmentOptions = false
        switch option {
        case .richText:
            voice.stop()
            showsFormatting = true
            if !isFocused { localFocusRequest = true }
        case .files:
            pickerDraft = photoDraft.generation
            isFileImporterPresented = true
        case .photos:
            pickerDraft = photoDraft.generation
            isPhotosPickerPresented = true
        case .camera:
            pickerDraft = photoDraft.generation
            isCameraPresented = true
        }
    }

    // Mic button — dictation toggle. While recording the glyph becomes an
    // animated waveform tinted with the accent color; the streaming transcript
    // lands in the text field after whatever was already typed.
    private var micButton: some View {
        Button {
            if voice.isActive {
                voice.stop()
            } else {
                let baseline = text.trimmingCharacters(in: .whitespacesAndNewlines)
                voice.start { transcript in
                    text = baseline.isEmpty ? transcript : baseline + " " + transcript
                }
            }
        } label: {
            Image(systemName: voice.isRecording ? "waveform" : "mic")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(voice.isRecording ? Style.Color.destructive : Style.Color.secondary)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: voice.isRecording)
                .frame(width: controlHitSize, height: controlHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isActive ? "Stop dictation" : "Start dictation")
    }

    private var sendButton: some View {
        Button {
            sendIfNeeded()
        } label: {
            ZStack {
                Circle()
                    .fill(
                        hasContent
                        ? Style.Color.composerSend
                        : Style.Color.secondary.opacity(0.2)
                    )
                    .frame(width: Style.Layout.actionButtonSize, height: Style.Layout.actionButtonSize)
                Icon("arrow-up")
                    .foregroundColor(
                        hasContent
                        ? Style.Color.composerSendForeground
                        : Style.Color.secondary
                    )
            }
            .frame(width: controlHitSize, height: controlHitSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sendLabel)
        .disabled(!hasContent || isPreparingAttachments)
    }

    func sendIfNeeded() {
        showsAttachmentOptions = false
        voice.stop()
        // Images, files or a staged link alone are sendable — text context is
        // optional. The host reads the photo draft and staged link (and
        // clears them) inside onSent.
        guard !isPreparingAttachments,
              hasContent
        else { return }
        guard onSent(text) else { return }
        suppressLayoutAnimation = true
        showsFormatting = false
        setExpanded(false)
        text = ""
        // Stays suppressed until the next focus change or fresh typing (see
        // the onChange re-arms on the body) — send state changes land
        // instantly across every commit they touch.
        // Height resets automatically: updateUIView clears the UITextView text,
        // then sizeThatFits returns single-line height in the same layout pass.
    }
}

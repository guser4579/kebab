import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - NonScrollingTextView

// Suppresses spurious contentOffset mutations when isScrollEnabled = false.
//
// UIKit internally calls scrollRangeToVisible (which calls setContentOffset)
// after layout events and text changes, even when the text view is not in
// scrolling mode. With a non-scrollable text view whose frame exactly matches
// its content height, any non-zero contentOffset produces a visible viewport
// jump — the text briefly appears shifted before the next layout pass corrects
// it. Blocking those calls keeps the viewport pinned at (0,0) during normal
// editing. An explicit reset to .zero is always permitted so that transitions
// from scrolling → non-scrolling mode can clear any accumulated offset.
private final class NonScrollingTextView: UITextView {
    /// When set, images on the pasteboard route into the composer's
    /// attachment pipeline instead of pasting into the text.
    var onPasteImages: (([UIImage]) -> Void)?
    /// When set, a pasted bare URL becomes a staged link attachment — the
    /// same treatment the Paste affordance produces.
    var onPasteLink: ((URL) -> Void)?

    override func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        if isScrollEnabled || contentOffset == .zero {
            super.setContentOffset(contentOffset, animated: animated)
        }
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), onPasteImages != nil, UIPasteboard.general.hasImages {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        if let onPasteImages, UIPasteboard.general.hasImages,
           let images = UIPasteboard.general.images, !images.isEmpty {
            onPasteImages(images)
            return
        }
        if let onPasteLink, let url = PastedLink.current() {
            onPasteLink(url)
            return
        }
        super.paste(sender)
    }
}

// MARK: - GrowingTextView (UITextView-backed)

private struct GrowingTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var isFocused: Bool
    /// External focus request (returning from full-screen) — consumed once honored.
    @Binding var requestFocus: Bool
    let maxHeight: CGFloat
    /// One truncated line: a draft resting collapsed.
    var isSingleLine = false
    /// Horizontal text insets vary by composer layout: tighter next to the
    /// inline + button, roomier when text owns the full row.
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    var onFocus: (() -> Void)?
    let onUserEdit: () -> Void
    /// Fires when the content height crosses the max-inline-height boundary
    /// (the composer's constrained state).
    var onConstrainedChange: ((Bool) -> Void)?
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
    private let minHeight: CGFloat       = 48

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let textView = NonScrollingTextView()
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
        textView.text      = text
        textView.onPasteImages = onPasteImages
        textView.onPasteLink = onPasteLink
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        (textView as? NonScrollingTextView)?.onPasteImages = onPasteImages
        (textView as? NonScrollingTextView)?.onPasteLink = onPasteLink
        if textView.text != text {
            textView.text = text
        }
        if textView.textContainerInset.left != leadingInset
            || textView.textContainerInset.right != trailingInset {
            var inset = textView.textContainerInset
            inset.left = leadingInset
            inset.right = trailingInset
            textView.textContainerInset = inset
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
        uiView: UITextView,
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

        let shouldScroll = fittedHeight > maxHeight
        if uiView.isScrollEnabled != shouldScroll {
            if !shouldScroll {
                // Clear any accumulated scroll position before disabling scroll
                // so content is anchored at the top in non-scrolling mode.
                uiView.contentOffset = .zero
            }
            uiView.isScrollEnabled = shouldScroll
            // Notify outside the layout pass — the owner mutates view state
            // (the expand affordance) in response.
            let constrained = shouldScroll
            DispatchQueue.main.async {
                onConstrainedChange?(constrained)
            }
        }

        return CGSize(width: width, height: min(maxHeight, max(minHeight, fittedHeight)))
    }

    // MARK: Coordinator

    class Coordinator: NSObject, UITextViewDelegate {
        var parent: GrowingTextView

        init(_ parent: GrowingTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.onUserEdit()
            parent.text = textView.text ?? ""
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused = true
            parent.onFocus?()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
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
    /// Returning from full screen: the draft rests as one line until focused.
    @Binding var restsCollapsed: Bool
    let sendLabel: String
    let onSent: (String) -> Bool
    var onFocus: (() -> Void)?
    /// Present ⇒ the constrained state shows the expand affordance, which
    /// hands this draft to the full-screen composer.
    var onExpandTapped: (() -> Void)?
    /// Present ⇒ the + menu offers Long note, which opens the full-screen
    /// composer on the draft as it stands.
    var onOpenLongNote: (() -> Void)?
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
        restsCollapsed: Binding<Bool> = .constant(false),
        sendLabel: String = "Send entry",
        onSent: @escaping (String) -> Bool,
        onFocus: (() -> Void)? = nil,
        onExpandTapped: (() -> Void)? = nil,
        onOpenLongNote: (() -> Void)? = nil,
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
        self._restsCollapsed = restsCollapsed
        self.sendLabel = sendLabel
        self.onSent = onSent
        self.onFocus = onFocus
        self.onExpandTapped = onExpandTapped
        self.onOpenLongNote = onOpenLongNote
        self.fileStager = fileStager
        self._observedStager = ObservedObject(wrappedValue: fileStager ?? .idle)
    }

    @State private var isFocused: Bool = false
    /// True while the text content exceeds the max inline height (internal
    /// scrolling active) — the composer's constrained state.
    @State private var isConstrained: Bool = false
    /// Armed by a send, cleared on the next focus change or fresh typing.
    /// While armed, every animation reaching the composer subtree is
    /// stripped (see the .transaction guard on the body): clearing the
    /// draft collapses the composer, and any animation in flight — the
    /// composerState layout animation or a host's ambient withAnimation —
    /// would walk the send button through that collapse. Send state
    /// changes must land instantly instead.
    @State private var suppressLayoutAnimation = false
    @StateObject private var voice = VoiceTranscriber()
    // Attachment picker presentation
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

    private var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !photoDraft.slots.isEmpty
            || hasFiles
            || attachedLink != nil
    }

    /// Paste is a permanent capability of attachment-capable composers — no
    /// clipboard-state gating, and kebab never inspects availability. The
    /// tap itself is the only clipboard read.
    private var showsPasteAffordance: Bool {
        allowsAttachments
    }

    private let composerOuterPadding:    CGFloat = Style.Spacing.x4
    private let buttonInset:             CGFloat = 6
    private let buttonSize:              CGFloat = 36

    /// Focused (or holding a draft) ⇒ text owns its own region above a stable
    /// action row — five levels of accommodation, one composer, one draft.
    private var showsCollapsedDraft: Bool {
        restsCollapsed && !isFocused && !voice.isRecording
    }

    private var isExpandedLayout: Bool {
        isFocused || (!text.isEmpty && !showsCollapsedDraft)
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
                HStack(alignment: .bottom, spacing: 0) {
                    if !isExpandedLayout && allowsAttachments {
                        attachMenuSlot
                            .padding(.bottom, buttonInset)
                    }
                    textArea
                    if !isExpandedLayout {
                        if showsPasteAffordance {
                            pasteChip
                                .padding(.bottom, buttonInset + 4)
                        }
                        micButton
                            .padding(.bottom, buttonInset)
                        sendButtonColumn
                            .padding(.leading, 4)
                            .padding(.trailing, buttonInset)
                    }
                }

                if isExpandedLayout {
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
            suppressLayoutAnimation ? nil : Style.Animation.composerState,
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
            if focused { restsCollapsed = false }
        }
        .onChange(of: voice.isRecording) { _, recording in
            if recording { restsCollapsed = false }
        }
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty {
                suppressLayoutAnimation = false
            }
        }
        // Liquid Glass capsule: feed content scrolls visibly behind the
        // composer. The subtle tint keeps placeholder/text contrast on the
        // dark theme without going opaque.
        .kebabGlass(in: RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius))
        // Over the glass rather than in it. A Menu inside a glass shape morphs
        // that whole shape into its popover, and the shape comes back on the
        // wrong tint for about a second after the menu closes.
        .overlay(alignment: .bottomLeading) {
            if showsControls && allowsAttachments {
                attachMenu
                    .padding(.leading, 4)
                    .padding(.bottom, buttonInset)
            }
        }
        .padding(.horizontal, composerOuterPadding)
        .padding(.bottom, isFocused ? Style.Spacing.x3 : 0)
        .onDisappear {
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

    // Text input area — ZStack holds the placeholder overlay and the live text view.
    // Neither element carries an explicit .frame(height:) here. The GrowingTextView
    // reports its ideal height via sizeThatFits; the ZStack sizes to that; the HStack
    // sizes to the tallest child. There is exactly one place in the layout tree that
    // drives the composer height, and it is the text view itself — not a @State mirror
    // of it applied back in three nested modifiers.
    private var textArea: some View {
        ZStack(alignment: .topLeading) {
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
                    // Mirrors GrowingTextView's 14/12 text insets — the 1pt
                    // top bias recenters Inter's line box against the
                    // trailing controls.
                    .padding(.top, 14)
                    .padding(.bottom, 12)
            }
            GrowingTextView(
                text: $text,
                isFocused: $isFocused,
                requestFocus: $requestFocus,
                maxHeight: maxHeight,
                isSingleLine: showsCollapsedDraft,
                leadingInset: textLeadingInset,
                trailingInset: textTrailingInset,
                onFocus: onFocus,
                onUserEdit: voice.stop,
                onConstrainedChange: { isConstrained = $0 },
                onPasteImages: allowsAttachments ? { appendPastedImages($0) } : nil,
                // Standard iOS paste of a bare URL converges on the same
                // staged-link attachment as the Paste affordance.
                onPasteLink: allowsAttachments ? { stageLink($0) } : nil
            )
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        // Restrained expand affordance: only once expansion is genuinely
        // useful (content exceeds the max inline height), floating clear of
        // text on a small scrim so the two never tangle.
        .overlay(alignment: .topTrailing) {
            if isConstrained, isExpandedLayout, onExpandTapped != nil {
                expandButton
                    .padding(.top, 6)
                    .padding(.trailing, 6)
            }
        }
    }

    private var expandButton: some View {
        Button {
            voice.stop()
            onExpandTapped?()
        } label: {
            // Outward chevrons: expand this draft into the full-screen
            // composer (whose header shows the inward inverse to collapse).
            Icon("chevrons-expand", glyphSize: Style.Icon.glyphSmall)
                .foregroundColor(Style.Color.secondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Style.Color.composerBackground.opacity(0.85)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    // Stable bottom action row for the expanded layout: + at the leading
    // edge, voice and send trailing. The row never moves while the text
    // region above it grows.
    private var actionRow: some View {
        HStack(spacing: 0) {
            if allowsAttachments {
                attachMenuSlot
            }
            if showsPasteAffordance {
                pasteChip
                    .padding(.leading, allowsAttachments ? 0 : Style.Spacing.x3)
            }
            Spacer(minLength: 0)
            micButton
            sendButton
                .padding(.leading, 4)
        }
        .padding(.trailing, buttonInset)
        .padding(.bottom, buttonInset)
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

    /// Holds the row's room for `attachMenu`, which floats over the glass.
    private var attachMenuSlot: some View {
        SwiftUI.Color.clear
            .frame(width: buttonSize, height: buttonSize)
            .padding(.leading, 4)
    }

    // "+" attach menu — Camera / Photos / Files, plus Long note on the root
    // composer. Images and files have their own caps, each refused as it comes.
    private var attachMenu: some View {
        Menu {
            Button {
                pickerDraft = photoDraft.generation
                isCameraPresented = true
            } label: {
                Label("Camera", systemImage: "camera")
            }
            Button {
                pickerDraft = photoDraft.generation
                isPhotosPickerPresented = true
            } label: {
                Label("Photos", systemImage: "photo.on.rectangle")
            }
            Button {
                pickerDraft = photoDraft.generation
                isFileImporterPresented = true
            } label: {
                Label("Files", systemImage: "folder")
            }
            if let onOpenLongNote {
                Button {
                    voice.stop()
                    onOpenLongNote()
                } label: {
                    Label("Long note", systemImage: "doc.text")
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(
                    photoDraft.slots.count >= ComposerPhotoDraft.limit && fileStager == nil
                        ? Style.Color.secondary.opacity(0.35)
                        : Style.Color.secondary
                )
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(Circle())
        }
        // Long note stays reachable even at the image cap; only fully disable the
        // menu when it has nothing left to offer.
        .disabled(photoDraft.slots.count >= ComposerPhotoDraft.limit && onOpenLongNote == nil && fileStager == nil)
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
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isActive ? "Stop dictation" : "Start dictation")
    }

    // Send button column — width is fixed; height fills the HStack naturally.
    // HStack(alignment: .bottom) pins the column's bottom edge to the composer
    // bottom, so the button stays anchored regardless of how tall the text grows.
    private var sendButtonColumn: some View {
        sendButton
            .padding(.bottom, buttonInset)
            .frame(width: 44, alignment: .bottom)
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
                    .frame(width: buttonSize, height: buttonSize)
                Icon("arrow-up")
                    .foregroundColor(
                        hasContent
                        ? Style.Color.composerSendForeground
                        : Style.Color.secondary
                    )
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sendLabel)
        .disabled(!hasContent || isPreparingAttachments)
    }

    func sendIfNeeded() {
        voice.stop()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Images, files or a staged link alone are sendable — text context is
        // optional. The host reads the photo draft and staged link (and
        // clears them) inside onSent.
        guard !isPreparingAttachments,
              !trimmed.isEmpty || !photoDraft.slots.isEmpty || hasFiles || attachedLink != nil
        else { return }
        guard onSent(text) else { return }
        suppressLayoutAnimation = true
        text = ""
        // Stays suppressed until the next focus change or fresh typing (see
        // the onChange re-arms on the body) — send state changes land
        // instantly across every commit they touch.
        // Height resets automatically: updateUIView clears the UITextView text,
        // then sizeThatFits returns single-line height in the same layout pass.
    }
}

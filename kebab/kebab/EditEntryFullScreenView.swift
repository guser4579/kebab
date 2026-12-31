import Combine
import SwiftUI

/// Kebab's full-screen editor keeps the same overlay, header and dismissal
/// for new thoughts, replies and edits.
struct FullScreenEntryEditor<Context: View>: View {
    @Binding var text: String
    @ObservedObject var photos: ComposerPhotoDraft
    @ObservedObject var files: ComposerFileStager
    @Binding var retained: [EntryAttachment]
    @Binding var stagedLink: URL?
    let selection: ComposerSelection
    let title: String
    let actionLabel: String
    var canEdit = true
    var notice: String? = nil
    var onClose: () -> Void
    var onSubmit: (String) async -> Bool
    @ViewBuilder var context: () -> Context

    @State private var showsOptions = false
    @State private var attachmentRequest: ComposerAttachmentRequest?
    @State private var focused = false
    @State private var requestsFocus = false
    @State private var returnsFromPickerToKeyboard = false
    @State private var isSubmitting = false
    @State private var issue: String?
    @StateObject private var formatting = FormattingBarModel()

    private var canSubmit: Bool {
        guard canEdit, !isSubmitting, !photos.blocksSend, !files.isStaging else { return false }
        return ComposerDocument(text).hasText || !retained.isEmpty || stagedLink != nil
            || !photos.slots.isEmpty || !files.files.isEmpty
    }

    var body: some View {
        editorSurface
            .composerOptionsHost()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("full-screen-entry-editor")
            .accessibilityAction(.escape, onClose)
            .modifier(ComposerAttachmentPicker(request: $attachmentRequest, importer: attachmentImport,
                                                onDismiss: resumeAfterPicker))
    }

    private var attachmentImport: ComposerAttachmentImport {
        ComposerAttachmentImport(photos: photos, files: files, selection: selection, retained: retained) { issue = $0 }
    }

    private var editorSurface: some View {
        VStack(spacing: 0) {
            header
            if let message = issue ?? notice ?? photos.notice ?? files.notice {
                Text(message)
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, 12)
            }
            attachmentPreviews
            FullScreenTextEditor(text: $text, focused: $focused, requestsFocus: $requestsFocus,
                                 selection: selection, pasteImporter: attachmentImport,
                                 onPasteLink: { stagedLink = $0 },
                                 focusOnOpen: canEdit,
                                 formatting: formatting)
                .disabled(!canEdit)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
            context()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, Style.Layout.entryContentPadding)
            actionRail
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Style.Color.background)
        .ignoresSafeArea(.container, edges: [.top, .bottom])
    }

    private var actionRail: some View {
        FormattingBar(model: formatting, attachmentsExpanded: showsOptions, onAttachments: { showsOptions.toggle() })
            .disabled(!canEdit)
            .anchorPreference(key: ComposerOptionsPreference.self, value: .bounds) { anchor in
                guard showsOptions else { return nil }
                return ComposerOptionsPresentation(anchor: anchor, offersRichText: false,
                    select: { option in
                        showsOptions = false
                        issue = nil
                        requestAttachment(.option(option))
                    }, dismiss: { showsOptions = false })
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.bottom, 16)
    }

    private func resumeAfterPicker() {
        if returnsFromPickerToKeyboard { requestsFocus = true }
        returnsFromPickerToKeyboard = false
    }

    private func requestAttachment(_ request: ComposerAttachmentRequest) {
        returnsFromPickerToKeyboard = focused
        attachmentRequest = request
    }

    private var header: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Style.Layout.pageHeaderTopOffset)
            ZStack {
                Text(title)
                    .font(Style.Typography.face(16, .medium))
                    .foregroundStyle(Style.Color.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Style.Icon.actionHit + Style.Spacing.x3)
                HStack {
                    Button(action: onClose) {
                        Icon("close").foregroundStyle(Style.Color.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close editor")
                    .disabled(isSubmitting)
                    Spacer(minLength: 0)
                    Button(action: submit) {
                        Icon(actionLabel == "Save" ? "tick-02" : "arrow-up")
                            .foregroundStyle(canSubmit ? Style.Color.composerSend : Style.Color.disabledForeground)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(actionLabel)
                    .accessibilityIdentifier("full-screen-editor-submit")
                    .disabled(!canSubmit)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Style.Spacing.x2)
                .frame(height: Style.Layout.pageHeaderRowHeight)
            }
            .frame(minHeight: Style.Layout.pageHeaderRowHeight)
            Color.clear.frame(height: 12)
            Rectangle().fill(Style.Color.separator).frame(height: 1)
        }
        .frame(maxWidth: .infinity)
        .background(Style.Color.background)
    }

    @ViewBuilder
    private var attachmentPreviews: some View {
        if !retained.isEmpty || !photos.slots.isEmpty || !files.files.isEmpty || stagedLink != nil || photos.restoreFailed {
            ComposerPreviewRow {
                if photos.restoreFailed {
                    ComposerPhotoDraftRecovery(photos: photos)
                }
                ForEach(retained.indices, id: \.self) { index in retainedTile(index: index) }
                ForEach(selection.orderedAttachments(photos: photos.slots, files: files.files)) { item in
                    switch item {
                    case .photo(let photo): photoTile(photo)
                    case .file(let file): fileTile(file)
                    }
                }
                if let stagedLink {
                    attachmentTile(name: "link", remove: { self.stagedLink = nil }) {
                        Label(stagedLink.rootDomainDisplay, systemImage: "link")
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("composer-link-preview")
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x2)
        }
    }

    @ViewBuilder
    private func retainedTile(index: Int) -> some View {
        let attachment = retained[index]
        if attachment.attachmentType == .image {
            let number = retained[..<index].filter { $0.attachmentType == .image }.count + 1
            ComposerPhotoPreview(source: .posted(attachment.url), number: number,
                remove: canEdit ? { retained.remove(at: index) } : nil)
        } else {
            let name = attachment.file?.name ?? URL(string: attachment.url)?.rootDomainDisplay ?? "Link"
            attachmentTile(name: name, remove: { retained.remove(at: index) }) {
                Label(name, systemImage: attachment.type == "file" ? "doc" : "link")
            }
        }
    }

    private func photoTile(_ photo: ComposerPhotoDraft.Slot) -> some View {
        let index = photos.slots.firstIndex { $0.id == photo.id } ?? 0
        let number = retained.filter { $0.attachmentType == .image }.count + index + 1
        return ComposerPhotoPreview(source: .draft(photo), number: number,
            remove: canEdit ? { photos.remove(photo.id) } : nil,
            retry: canEdit ? {
                if !photos.retry(photo.id) { requestAttachment(.replacePhoto(photo.id)) }
            } : nil)
    }

    private func fileTile(_ file: ComposerFile) -> some View {
        attachmentTile(name: file.name, remove: { files.remove(id: file.id) }) {
            if let thumbnail = file.thumbnail {
                Image(uiImage: thumbnail).resizable().scaledToFill()
            } else if let progress = file.progress {
                ProgressView(value: progress)
            } else if file.pending == nil {
                ProgressView()
            } else {
                Label(file.name, systemImage: "doc")
            }
        }
    }

    private func attachmentTile<Preview: View>(name: String, remove: @escaping () -> Void,
                                               @ViewBuilder preview: () -> Preview) -> some View {
        preview()
            .font(Style.Typography.meta())
            .lineLimit(1)
            .frame(width: 80, height: 52)
            .background(Style.Color.composerBackground)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .topTrailing) {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Style.Color.secondary, Style.Color.background)
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(name)")
                .disabled(!canEdit)
                .opacity(canEdit ? 1 : 0)
            }
    }

    private func submit() {
        guard canSubmit else { return }
        isSubmitting = true
        let content = text.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let saved = await onSubmit(content)
            isSubmitting = false
            if saved {
                if title != "Edit" { text = "" }
                selection.reset()
                dismissEditorKeyboard()
                onClose()
            } else {
                issue = "Couldn’t save. Your draft is here to try again."
            }
        }
    }
}

@MainActor
func dismissEditorKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// The existing three-dot Edit route. Its attachment changes are staged apart
/// from the posted entry until the user saves.
struct EditEntryFullScreenView: View {
    let entry: Entry
    let initialText: String
    @ObservedObject var feedViewModel: FeedViewModel
    let onDismiss: () -> Void

    @Environment(\.partialSheets) private var partialSheets
    @State private var text: String
    @State private var retained: [EntryAttachment]
    @State private var link: URL?
    @StateObject private var photos: ComposerPhotoDraft
    @StateObject private var files: ComposerFileStager
    @State private var selection = ComposerSelection()
    @State private var draftRevision: Int
    @State private var didSave = false

    private struct Draft: Codable {
        let text: String
        let attachments: [EntryAttachment]
        let revision: Int
        let link: URL?
    }

    private var draftKey: String { "composer.edit.\(entry.user_id).\(entry.id)" }

    init(entry: Entry, initialText: String, feedViewModel: FeedViewModel,
         onDismiss: @escaping () -> Void) {
        self.entry = entry
        self.initialText = initialText
        self.feedViewModel = feedViewModel
        self.onDismiss = onDismiss
        _text = State(initialValue: initialText)
        _retained = State(initialValue: entry.attachments ?? [])
        _draftRevision = State(initialValue: entry.revision)
        let scope = "edit-" + entry.id.uuidString
        _photos = StateObject(wrappedValue: ComposerPhotoDraft(scope: scope))
        _files = StateObject(wrappedValue: ComposerFileStager(scope: scope))
    }

    var body: some View {
        if let pending = feedViewModel.pendingEditorUpdate(entry.id) {
            let message = pending.failed
                ? (pending.attempts == 409 ? "This entry changed. Review your saved edit before retrying."
                                           : "Couldn’t sync this edit. Your changes are saved here.")
                : "Your edit is saved on this device and will sync when connected."
            FullScreenEntryEditor(text: .constant(pending.content), photos: photos, files: files,
                                  retained: .constant(feedViewModel.stagedEditorAttachments(pending)),
                                  stagedLink: .constant(nil), selection: selection, title: "Edit", actionLabel: "Save",
                                  canEdit: false, notice: message, onClose: dismiss, onSubmit: { _ in false }) {
                if pending.failed {
                    HStack {
                        Button("Discard edit", role: .destructive) {
                            confirmDiscard { feedViewModel.discardEditorUpdate(pending) }
                        }
                        Button("Retry save") {
                            if feedViewModel.retryEditorUpdate(pending, reviewed: entry) { dismiss() }
                        }
                    }
                    .font(Style.Typography.meta())
                    .frame(minHeight: 44)
                }
            }
        } else {
            FullScreenEntryEditor(text: $text, photos: photos, files: files, retained: $retained,
                                  stagedLink: $link, selection: selection, title: "Edit", actionLabel: "Save",
                                  notice: draftRevision == entry.revision ? nil : "This entry changed since you started editing.",
                                  onClose: close, onSubmit: save) { EmptyView() }
                .onAppear(perform: restoreDraft)
                .onChange(of: text) { _, _ in persistDraft() }
                .onChange(of: retained) { _, _ in persistDraft() }
                .onChange(of: link) { _, _ in persistDraft() }
        }
    }

    private func confirmDiscard(_ discard: @escaping () -> Void) {
        partialSheets?.present { sheet in
            EntryPartialSheet(title: "Discard this unsynced edit?", onDismiss: { sheet.dismiss() }) {
                VStack(spacing: 0) {
                    EntryPartialSheetRow(title: "Discard edit", role: .destructive, action: {
                        sheet.dismiss(after: discard)
                    }) {
                        Image(systemName: "trash")
                    } trailing: { EmptyView() }
                    EntryPartialSheetRow(title: "Cancel", role: .cancel, action: { sheet.dismiss() }) {
                        Image(systemName: "xmark")
                    } trailing: { EmptyView() }
                }
                .padding(.top, Style.Spacing.x3)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            }
        }
    }

    private func restoreDraft() {
        guard feedViewModel.currentUserId == entry.user_id else { return }
        photos.configure(owner: entry.user_id)
        files.configure(owner: entry.user_id)
        selection.configureAttachments(owner: entry.user_id, scope: photos.scope)
        if let bytes = UserDefaults.standard.data(forKey: draftKey),
           let draft = try? JSONDecoder().decode(Draft.self, from: bytes) {
            text = draft.text
            retained = draft.attachments
            draftRevision = draft.revision
            link = draft.link
        }
    }

    private func persistDraft() {
        guard feedViewModel.currentUserId == entry.user_id,
              feedViewModel.pendingEditorUpdate(entry.id) == nil else { return }
        let draft = Draft(text: text, attachments: retained, revision: draftRevision, link: link)
        if let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: draftKey) }
    }

    private func dismiss() {
        dismissEditorKeyboard()
        onDismiss()
    }

    private func close() {
        if !didSave && hasAttachmentDraft {
            persistDraft()
            dismiss()
            return
        }
        for photo in photos.slots { photos.remove(photo.id) }
        for file in files.files { files.remove(id: file.id) }
        selection.reset()
        UserDefaults.standard.removeObject(forKey: draftKey)
        dismiss()
    }

    private var hasAttachmentDraft: Bool {
        link != nil || !files.files.isEmpty || !photos.slots.isEmpty || photos.restoreFailed
            || retained.filter { $0.attachmentType == .image } != entry.imageAttachments
    }

    private func save(_ draftText: String) async -> Bool {
        let newLink = retained.contains { $0.attachmentType == .link && $0.url == link?.absoluteString } ? nil : link
        let content = PastedLink.appending(newLink, to: draftText)
        let unchanged = retained == (entry.attachments ?? []) && photos.slots.isEmpty && files.files.isEmpty
            && content == initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if unchanged {
            didSave = true
            return true
        }
        let base = entry.withContent(entry.content, revision: draftRevision)
        didSave = feedViewModel.queueAttachmentEdit(entry: base, content: content, retained: retained,
                                                   photos: photos, files: files, order: selection.attachmentOrder)
        return didSave
    }
}

/// Reply drafts own the same photo and file stagers as entry drafts. The
/// parent scopes their local records without exposing a collection picker.
@MainActor
final class ReplyEditorDraft: ObservableObject {
    let photos: ComposerPhotoDraft
    let files: ComposerFileStager
    let selection = ComposerSelection()
    let parent: UUID
    private var linkKey: String?
    @Published var link: URL? {
        didSet {
            if let linkKey { UserDefaults.standard.set(link?.absoluteString, forKey: linkKey) }
        }
    }

    init(parent: UUID) {
        self.parent = parent
        photos = ComposerPhotoDraft(scope: parent.uuidString)
        files = ComposerFileStager(scope: parent.uuidString)
    }

    func configure(owner: UUID?, notice: @escaping (String) -> Void) {
        let key = owner.map { ComposerReplyDraft.key(owner: $0, parent: parent) + ".link" }
        if key != linkKey {
            linkKey = key
            link = key.flatMap(UserDefaults.standard.string(forKey:)).flatMap(URL.init(string:))
        }
        photos.onNotice = notice
        files.onNotice = notice
        photos.configure(owner: owner)
        files.configure(owner: owner)
        selection.configureAttachments(owner: owner, scope: parent.uuidString)
    }

    func send(_ text: String, parent: Entry, feed: FeedViewModel) -> Bool {
        guard !photos.blocksSend, !files.isStaging else { return false }
        let content = PastedLink.appending(link, to: text)
        let queued: Bool
        if photos.slots.isEmpty, files.files.isEmpty {
            queued = feed.queueReply(content: content, parentId: parent.id, rootId: parent.root_id ?? parent.id,
                                     depth: parent.depth + 1, shareContextID: parent.share_context_id)
        } else {
            queued = feed.queueAttachmentReply(content: content, parent: parent, photos: photos,
                                               files: files, order: selection.attachmentOrder)
        }
        if queued { link = nil }
        return queued
    }
}

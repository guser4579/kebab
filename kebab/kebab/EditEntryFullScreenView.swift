import Combine
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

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
    var attachmentMenuInitiallyOpen = false
    var canEdit = true
    var notice: String? = nil
    var onClose: () -> Void
    var onSubmit: (String) async -> Bool
    @ViewBuilder var context: () -> Context

    @State private var showsOptions = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var showsCamera = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var pickerGeneration: UUID?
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
            .onAppear { showsOptions = attachmentMenuInitiallyOpen }
            .photosPicker(isPresented: $showsPhotos, selection: $photoSelection,
                          maxSelectionCount: selectionLimit, selectionBehavior: .ordered,
                          matching: .any(of: [.images, .videos]))
            .onChange(of: photoSelection) { _, items in importPhotos(items) }
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.item],
                          allowsMultipleSelection: true, onCompletion: importFiles)
            .fullScreenCover(isPresented: $showsCamera) {
                CameraPicker { image in
                    guard pickerGeneration == photos.generation else { return }
                    addImages([image])
                }
                .ignoresSafeArea()
            }
    }

    private var availablePhotos: Int {
        ComposerPhotoDraft.limit - photos.slots.count - retained.filter { $0.type == "image" }.count
    }

    private var availableFiles: Int {
        FileLimits.maxFiles - files.files.count - retained.filter { $0.type == "file" }.count
    }

    private var selectionLimit: Int { max(1, max(0, availablePhotos) + max(0, availableFiles)) }

    private var editorSurface: some View {
        VStack(spacing: 0) {
            header
            if let message = issue ?? notice ?? photos.notice ?? files.notice {
                Text(message)
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, 12)
            }
            FullScreenTextEditor(text: $text, selection: selection, onPasteImages: addImages,
                                 onPasteLink: title == "New entry" ? { stagedLink = $0 } : nil,
                                 focusOnOpen: canEdit && (!attachmentMenuInitiallyOpen || selection.returnsToKeyboard),
                                 formatting: formatting)
                .disabled(!canEdit)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
            attachmentPreviews
                .padding(.horizontal, Style.Layout.entryContentPadding)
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
        HStack(spacing: Style.Spacing.base) {
            Button { showsOptions.toggle() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canEdit)
            .accessibilityLabel("Attachments")
            .accessibilityIdentifier("full-screen-attachments-toggle")

            FormattingBar(model: formatting, integrated: true)
                .disabled(!canEdit)
        }
        .foregroundStyle(Style.Color.secondary)
        .padding(.horizontal, Style.Layout.entryContentPadding)
        .anchorPreference(key: ComposerOptionsPreference.self, value: .bounds) { anchor in
            guard showsOptions else { return nil }
            return ComposerOptionsPresentation(anchor: anchor, offersRichText: false,
                select: openPicker, dismiss: { showsOptions = false })
        }
        .padding(.bottom, 16)
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoSelection = []
        guard pickerGeneration == photos.generation else { return }
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                guard canAddFile() else { continue }
                let count = files.files.count
                files.add(pickedVideo: item)
                if files.files.count > count { selection.recordAttachment(files.files.last?.id) }
            } else {
                addPhoto {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
                    return await PendingImage.staged(fromData: data)
                }
            }
        }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        guard pickerGeneration == photos.generation, case .success(let urls) = result else { return }
        for url in urls {
            if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
                addPhoto {
                    let data = await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return try? Data(contentsOf: url, options: .mappedIfSafe)
                    }.value
                    guard let data else { return nil }
                    return await PendingImage.staged(fromData: data)
                }
            } else {
                guard canAddFile() else { continue }
                let count = files.files.count
                files.add(importedFile: url)
                if files.files.count > count { selection.recordAttachment(files.files.last?.id) }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 60)
            ZStack {
                Text(title)
                    .font(Style.Typography.face(16, .medium))
                    .foregroundStyle(Style.Color.primaryText)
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
                            .foregroundStyle(canSubmit ? Style.Color.composerSend : Style.Color.secondary.opacity(0.35))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(actionLabel)
                    .accessibilityIdentifier("full-screen-editor-submit")
                    .disabled(!canSubmit)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Style.Spacing.x2)
                .frame(height: 24)
            }
            .frame(height: 24)
            Color.clear.frame(height: 12)
            Rectangle().fill(Style.Color.separator).frame(height: 1)
        }
        .frame(maxWidth: .infinity)
        .background(Style.Color.background)
    }

    private var attachmentPreviews: some View {
        Group {
            if !retained.isEmpty || !photos.slots.isEmpty || !files.files.isEmpty || stagedLink != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Style.Spacing.x2) {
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
                        }
                    }
                }
                .frame(height: 68)
            }
        }
    }

    private func retainedTile(index: Int) -> some View {
        let attachment = retained[index]
        let name = attachment.file?.name ?? URL(string: attachment.url)?.rootDomainDisplay ?? "Link"
        return attachmentTile(name: attachment.type == "image" ? "photo" : name,
                              remove: { retained.remove(at: index) }) {
            if attachment.type == "image" {
                JournalThumbnail(reference: attachment.url)
            } else {
                Label(name, systemImage: attachment.type == "file" ? "doc" : "link")
            }
        }
    }

    private func photoTile(_ photo: ComposerPhotoDraft.Slot) -> some View {
        attachmentTile(name: "photo", remove: { photos.remove(photo.id) }) {
            if let image = photo.image?.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if photo.unavailable {
                Image(systemName: "exclamationmark.triangle")
            } else {
                ProgressView()
            }
        }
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

    private func canAddFile() -> Bool {
        guard availableFiles > 0 else { issue = "You can attach up to four files."; return false }
        issue = nil
        return true
    }

    private func addPhoto(_ prepare: @escaping @MainActor () async -> PendingImage?) {
        guard availablePhotos > 0 else { issue = "You can attach up to four photos."; return }
        issue = nil
        let count = photos.slots.count
        photos.add(prepare)
        if photos.slots.count > count { selection.recordAttachment(photos.slots.last?.id) }
    }

    private func addImages(_ images: [UIImage]) {
        for image in images { addPhoto { await PendingImage.staged(fromImage: image) } }
    }

    private func openPicker(_ option: ComposerOption) {
        showsOptions = false
        pickerGeneration = photos.generation
        switch option {
        case .photos: showsPhotos = true
        case .files: showsFiles = true
        case .camera:
            if UIImagePickerController.isSourceTypeAvailable(.camera) { showsCamera = true }
            else { issue = "Camera is unavailable on this device." }
        case .richText: break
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

    @State private var text: String
    @State private var retained: [EntryAttachment]
    @StateObject private var photos: ComposerPhotoDraft
    @StateObject private var files: ComposerFileStager
    @State private var selection = ComposerSelection()
    @State private var draftRevision: Int
    @State private var confirmsDiscard = false

    private struct Draft: Codable {
        let text: String
        let attachments: [EntryAttachment]
        let revision: Int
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
                        Button("Discard edit", role: .destructive) { confirmsDiscard = true }
                        Button("Retry save") {
                            if feedViewModel.retryEditorUpdate(pending, reviewed: entry) { dismiss() }
                        }
                    }
                    .font(Style.Typography.meta())
                    .frame(minHeight: 44)
                }
            }
            .confirmationDialog("Discard this unsynced edit?", isPresented: $confirmsDiscard) {
                Button("Discard edit", role: .destructive) { feedViewModel.discardEditorUpdate(pending) }
            }
        } else {
            FullScreenEntryEditor(text: $text, photos: photos, files: files, retained: $retained,
                                  stagedLink: .constant(nil), selection: selection, title: "Edit", actionLabel: "Save",
                                  notice: draftRevision == entry.revision ? nil : "This entry changed since you started editing.",
                                  onClose: close, onSubmit: save) { EmptyView() }
                .onAppear(perform: restoreDraft)
                .onChange(of: text) { _, _ in persistDraft() }
                .onChange(of: retained) { _, _ in persistDraft() }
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
        }
    }

    private func persistDraft() {
        guard feedViewModel.currentUserId == entry.user_id,
              feedViewModel.pendingEditorUpdate(entry.id) == nil else { return }
        let draft = Draft(text: text, attachments: retained, revision: draftRevision)
        if let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: draftKey) }
    }

    private func dismiss() {
        dismissEditorKeyboard()
        onDismiss()
    }

    private func close() {
        for photo in photos.slots { photos.remove(photo.id) }
        for file in files.files { files.remove(id: file.id) }
        selection.reset()
        UserDefaults.standard.removeObject(forKey: draftKey)
        dismiss()
    }

    private func save(_ content: String) async -> Bool {
        let unchanged = retained == (entry.attachments ?? []) && photos.slots.isEmpty && files.files.isEmpty
            && content == initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if unchanged { return true }
        let base = entry.withContent(entry.content, revision: draftRevision)
        return feedViewModel.queueAttachmentEdit(entry: base, content: content, retained: retained,
                                                 photos: photos, files: files, order: selection.attachmentOrder)
    }
}

struct EditorCollectionPicker: View {
    let collections: [Collection]
    let selection: UUID?
    let onSelect: (UUID?) -> Void

    private var parent: Collection? {
        guard let picked = collections.first(where: { $0.id == selection }) else { return nil }
        if let parentID = picked.parentId { return collections.first { $0.id == parentID } }
        return picked
    }

    var body: some View {
        HStack(spacing: Style.Spacing.x2) {
            Menu {
                Button { onSelect(nil) } label: {
                    if parent == nil { Label("All entries", systemImage: "checkmark") } else { Text("All entries") }
                }
                ForEach(collections.filter { $0.parentId == nil }) { item in
                    Button { onSelect(item.id) } label: {
                        if item.id == parent?.id { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                    }
                }
            } label: { label(parent?.name ?? "All entries") }
            .accessibilityLabel("Collection")
            .accessibilityValue(parent?.name ?? "All entries")
            if let parent {
                let children = collections.filter { $0.parentId == parent.id }
                if !children.isEmpty {
                    Menu {
                        Button("No sub-collection") { onSelect(parent.id) }
                        ForEach(children) { item in
                            Button { onSelect(item.id) } label: {
                                if item.id == selection { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                            }
                        }
                    } label: { label(children.first { $0.id == selection }?.name ?? "Sub-collection") }
                    .accessibilityLabel("Sub-collection")
                    .accessibilityValue(children.first { $0.id == selection }?.name ?? "None")
                }
            }
        }
    }

    private func label(_ name: String) -> some View {
        Label(name, systemImage: "chevron.up.chevron.down")
            .labelStyle(.titleOnly)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(Style.Color.composerBackground, in: Capsule())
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

    init(parent: UUID) {
        self.parent = parent
        photos = ComposerPhotoDraft(scope: parent.uuidString)
        files = ComposerFileStager(scope: parent.uuidString)
    }

    func configure(owner: UUID?, notice: @escaping (String) -> Void) {
        photos.onNotice = notice
        files.onNotice = notice
        photos.configure(owner: owner)
        files.configure(owner: owner)
        selection.configureAttachments(owner: owner, scope: parent.uuidString)
    }

    func send(_ content: String, parent: Entry, feed: FeedViewModel) -> Bool {
        guard !photos.blocksSend, !files.isStaging else { return false }
        if photos.slots.isEmpty, files.files.isEmpty {
            return feed.queueReply(content: content, parentId: parent.id, rootId: parent.root_id ?? parent.id,
                                   depth: parent.depth + 1, shareContextID: parent.share_context_id)
        }
        return feed.queueAttachmentReply(content: content, parent: parent, photos: photos,
                                         files: files, order: selection.attachmentOrder)
    }
}

//
//  ComposerAttachments.swift
//  kebab
//

import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The compact and full-screen composers import into the same durable draft.
@MainActor
struct ComposerAttachmentImport {
    let photos: ComposerPhotoDraft
    let files: ComposerFileStager
    let selection: ComposerSelection?
    var retained: [EntryAttachment] = []
    let onNotice: (String) -> Void

    private var availablePhotos: Int {
        ComposerPhotoDraft.limit - photos.slots.count - retained.filter { $0.attachmentType == .image }.count
    }

    private var availableFiles: Int {
        FileLimits.maxFiles - files.files.count - retained.filter { $0.attachmentType == .file }.count
    }

    var selectionLimit: Int { max(1, max(0, availablePhotos) + max(0, availableFiles)) }

    func addImages(_ images: [UIImage]) {
        for image in images { addPhoto { await PendingImage.staged(fromImage: image) } }
    }

    @discardableResult
    func importPasteItems(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            guard let type = ComposerPasteItem.attachmentType(in: provider.registeredTypeIdentifiers) else { continue }
            handled = true
            if type.conforms(to: .image) {
                addPhoto {
                    if let data = await ComposerPasteItem.imageData(from: provider, type: type),
                       let image = await PendingImage.staged(fromData: data) { return image }
                    if let image = await ComposerPasteItem.image(from: provider) {
                        return await PendingImage.staged(fromImage: image)
                    }
                    return nil
                }
            } else {
                addFile { files.add(pastedFile: provider, type: type) }
            }
        }
        return handled
    }

    func importPhotos(_ items: [PhotosPickerItem], replacing photoID: UUID? = nil) {
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                addFile { files.add(pickedVideo: item) }
            } else {
                let prepare: ComposerPhotoDraft.Preparation = {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
                    return await PendingImage.staged(fromData: data)
                }
                if let photoID { photos.replaceUnavailable(photoID, using: prepare) }
                else { addPhoto(prepare) }
            }
        }
    }

    func importFiles(_ urls: [URL]) {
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
                addFile { files.add(importedFile: url) }
            }
        }
    }

    private func addPhoto(_ prepare: @escaping ComposerPhotoDraft.Preparation) {
        guard availablePhotos > 0 else { onNotice("You can attach up to four photos."); return }
        let count = photos.slots.count
        photos.add(prepare)
        if photos.slots.count > count { selection?.recordAttachment(photos.slots.last?.id) }
    }

    private func addFile(_ stage: () -> Void) {
        guard availableFiles > 0 else { onNotice("You can attach up to four files."); return }
        let count = files.files.count
        stage()
        if files.files.count > count { selection?.recordAttachment(files.files.last?.id) }
    }
}

nonisolated enum ComposerPasteItem {
    static func attachmentType(in identifiers: [String]) -> UTType? {
        let types = identifiers.compactMap { UTType($0) }
        if let image = types.first(where: { $0.conforms(to: .image) }) { return image }
        return types.first {
            $0.conforms(to: .data) && $0.preferredFilenameExtension != nil &&
                !$0.conforms(to: .text) && !$0.conforms(to: .url) && !$0.conforms(to: .rtfd) &&
                $0 != .data && $0 != .propertyList
        }
    }

    static func imageData(from provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    static func image(from provider: NSItemProvider) async -> UIImage? {
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { image, _ in
                continuation.resume(returning: image as? UIImage)
            }
        }
    }
}

enum ComposerAttachmentRequest: Equatable {
    case option(ComposerOption)
    case replacePhoto(UUID)
}

/// Owns only the system picker presentations. The host keeps its editor,
/// keyboard handoff and attachments independent of those presentations.
struct ComposerAttachmentPicker: ViewModifier {
    @Binding var request: ComposerAttachmentRequest?
    let importer: ComposerAttachmentImport
    var onDismiss: () -> Void = {}

    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var showsCamera = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var pickerGeneration: UUID?
    @State private var replacingPhoto: UUID?

    private var isPresenting: Bool { showsPhotos || showsFiles || showsCamera }
    private var isCurrentDraft: Bool { pickerGeneration == importer.photos.generation }

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, option in
                guard let option else { return }
                request = nil
                open(option)
            }
            .onChange(of: isPresenting) { wasPresenting, isPresenting in
                if wasPresenting && !isPresenting && isCurrentDraft { onDismiss() }
            }
            .photosPicker(isPresented: $showsPhotos, selection: $photoSelection,
                          maxSelectionCount: replacingPhoto == nil ? importer.selectionLimit : 1,
                          selectionBehavior: .ordered,
                          matching: replacingPhoto == nil ? .any(of: [.images, .videos]) : .images)
            .onChange(of: photoSelection) { _, items in
                guard !items.isEmpty else { return }
                photoSelection = []
                if isCurrentDraft { importer.importPhotos(items, replacing: replacingPhoto) }
            }
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                guard isCurrentDraft else { return }
                switch result {
                case .success(let urls): importer.importFiles(urls)
                case .failure(let error):
                    if (error as? CocoaError)?.code != .userCancelled {
                        importer.onNotice("Couldn’t open the selected files.")
                    }
                }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CameraPicker { image in
                    if isCurrentDraft { importer.addImages([image]) }
                }
                .ignoresSafeArea()
            }
    }

    private func open(_ request: ComposerAttachmentRequest) {
        guard !isPresenting else { return }
        pickerGeneration = importer.photos.generation
        if case .replacePhoto(let id) = request {
            replacingPhoto = id
            showsPhotos = true
            return
        }
        replacingPhoto = nil
        guard case .option(let option) = request else { return }
        switch option {
        case .photos: showsPhotos = true
        case .files: showsFiles = true
        case .camera:
            if UIImagePickerController.isSourceTypeAvailable(.camera) { showsCamera = true }
            else { importer.onNotice("Camera is unavailable on this device.") }
        case .richText: break
        }
    }
}

/// An image staged in the composer, not yet uploaded. Uploads happen on send.
///
/// Staging is where ALL expensive image work happens: the upload-ceiling
/// downscale and the JPEG encode both run off the main actor at attach time,
/// so full-resolution camera originals never survive past this point and the
/// send tap never pays for resize/encode/decode work.
struct PendingImage: Identifiable, Equatable {
    let id = UUID()
    /// Display + upload-source image, already ≤ the 2048pt upload ceiling.
    let image: UIImage
    /// Upload-ready JPEG bytes — the exact payload the outbox stages and the
    /// flush uploads, encoded once.
    let jpegData: Data

    /// Stages raw picked/imported bytes (Photos picker, Files, image paste
    /// data): downsampled decode + JPEG encode, off the main actor.
    static func staged(fromData data: Data) async -> PendingImage? {
        await Task.detached(priority: .userInitiated) {
            guard let image = ImageDecode.downsampled(data),
                  let jpeg = try? AttachmentStorage.jpegData(from: image)
            else { return nil }
            return PendingImage(image: image, jpegData: jpeg)
        }.value
    }

    /// Stages an in-memory capture (camera, pasted UIImage) the same way.
    static func staged(fromImage source: UIImage) async -> PendingImage? {
        await Task.detached(priority: .userInitiated) {
            guard let jpeg = try? AttachmentStorage.jpegData(from: source),
                  let image = ImageDecode.downsampled(jpeg)
            else { return nil }
            return PendingImage(image: image, jpegData: jpeg)
        }.value
    }
}

/// A bare web URL uses the existing staged-link preview. Text that includes
/// prose retains the native Paste behavior.
nonisolated enum PastedLink {
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Comments and editor mutations already support URL paragraphs through
    /// the authenticated body. Keep the original URL and avoid inserting
    /// a second copy when it already has its own paragraph.
    static func appending(_ url: URL?, to content: String) -> String {
        guard let url, !Markup.plainText(content).split(separator: "\n").contains(where: {
            from(string: String($0)) == url
        }) else { return content }
        var paragraph = ComposerDocument()
        paragraph.replace(NSRange(location: 0, length: 0), with: url.absoluteString)
        return content.isEmpty ? paragraph.content : content + "\n\n" + paragraph.content
    }

    /// The URL the pasteboard is currently offering, or nil when its content
    /// isn't a bare URL. Prose that merely *contains* a URL deliberately
    /// returns nil: that pastes as ordinary text and is still parsed at send.
    /// Reads only after an explicit native Paste command.
    @MainActor static func current() -> URL? {
        let pasteboard = UIPasteboard.general
        if let string = pasteboard.string {
            return from(string: string)
        }
        return pasteboard.url?.webDestination
    }

    /// Link-shape decision for a pasted string, wherever it came from —
    /// identical normalization for the pasteboard path and the system
    /// paste-control payload path.
    static func from(string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace })
        else { return nil }

        if let direct = URL(string: trimmed), direct.scheme != nil {
            return direct.webDestination
        }
        if let detector,
           let match = detector.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           match.range == NSRange(trimmed.startIndex..., in: trimmed),
           let detected = match.url?.webDestination {
            return detected
        }
        // Bare host ("nytimes.com") — only when it looks like a domain.
        if trimmed.contains("."), let assumed = URL(string: "https://" + trimmed) {
            return assumed.webDestination
        }
        return nil
    }
}

/// A URL staged in the composer as a compact chip. The full URL is preserved
/// underneath; only the root domain (and favicon when available) shows.
extension URL {
    var webDestination: URL? {
        guard let scheme = scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host, !host.isEmpty, user == nil, password == nil else { return nil }
        return self
    }

    /// Automatic previews are for named websites. Local and literal-address
    /// links stay usable as explicit taps without background metadata lookups.
    var automaticPreviewURL: URL? {
        guard webDestination != nil, let host = host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")),
              host.contains("."), !host.contains(":"),
              !host.allSatisfy({ $0.isNumber || $0 == "." }),
              !["localhost", "local", "internal", "home.arpa"].contains(where: { host == $0 || host.hasSuffix("." + $0) })
        else { return nil }
        return self
    }

    /// "www.nytimes.com" → "nytimes.com"
    var rootDomainDisplay: String {
        guard let host else { return absoluteString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Best-effort favicon location — an enhancement, never a dependency.
    var faviconURL: URL? {
        guard automaticPreviewURL != nil, let host, let scheme else { return nil }
        return URL(string: "\(scheme)://\(host)/favicon.ico")
    }
}

/// Compact staged-link chip: favicon (falling back to the link glyph), root
/// domain, and a removal ×. Shared between the inline composer and the
/// full-screen composer. Removing the link never touches written context.
struct ComposerLinkChip: View {

    let url: URL
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            LinkFavicon(faviconURL: url.faviconURL, size: 16) {
                Icon("link-02", glyphSize: Style.Icon.glyphSmall)
                    .foregroundColor(Style.Color.secondary)
            }
            .frame(width: 16, height: 16)

            Text(url.rootDomainDisplay)
                .font(Style.Typography.meta())
                .foregroundColor(Style.Color.primaryText)
                .lineLimit(1)

            Button {
                onRemove()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Style.Color.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove link")
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(height: 32)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("composer-link-preview")
        .background(
            Capsule()
                .fill(Style.Color.composerBackground)
                .overlay(Capsule().stroke(Style.Color.separator, lineWidth: 1))
        )
    }
}

/// Staged files with per-file remove, shared between the inline composer and
/// the full-screen composer. Scrolls sideways, like the image strip.
struct ComposerFileStrip: View {

    @ObservedObject var stager: ComposerFileStager

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(stager.files) { file in
                    chip(file)
                }
            }
        }
    }

    private func chip(_ file: ComposerFile) -> some View {
        HStack(spacing: 8) {
            Group {
                if let thumbnail = file.thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Icon(FileIcon.name(forKind: file.kind, filename: file.name), glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                }
            }
            .frame(width: 24, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 0) {
                Text(file.name)
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 140, alignment: .leading)

                if let pending = file.pending {
                    Text(FileMeta.byteCount(pending.size))
                        .font(Style.Typography.face(11))
                        .foregroundColor(Style.Color.secondary)
                } else if let progress = file.progress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(Style.Color.primaryText)
                        .frame(width: 80)
                } else {
                    Text("Attaching")
                        .font(Style.Typography.face(11))
                        .foregroundColor(Style.Color.secondary)
                }
            }

            Button {
                stager.remove(id: file.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Style.Color.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(file.name)")
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Style.Color.composerBackground)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Style.Color.separator, lineWidth: 1))
        )
    }
}

/// Staged image thumbnails with per-image remove — shared between the inline
/// composer and the full-screen composer so attachment state and order look
/// identical in both. Scrolls horizontally rather than growing vertically.
struct ComposerThumbnailStrip: View {

    @ObservedObject var draft: ComposerPhotoDraft

    var body: some View {
        if draft.restoreFailed {
            Button("Couldn’t open draft photos. Retry") { draft.restore() }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(draft.slots) { slot in
                        ZStack(alignment: .topTrailing) {
                            Group {
                                if let image = slot.image {
                                    Image(uiImage: image.image).resizable().scaledToFill()
                                } else if slot.unavailable {
                                    Image(systemName: "exclamationmark.triangle")
                                        .accessibilityLabel("Photo unavailable")
                                } else {
                                    ProgressView("Preparing photo").labelsHidden()
                                }
                            }
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button {
                                draft.remove(slot.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .padding(2)
                                    .frame(width: 32, height: 32, alignment: .topTrailing)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Remove photo")
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Minimal camera capture wrapper. Photos and Files use native SwiftUI
/// pickers; UIImagePickerController remains the simplest camera path.
struct CameraPicker: UIViewControllerRepresentable {

    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onCapture(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

import SwiftUI
import UIKit

nonisolated enum SearchRecentKind: String, CaseIterable, Identifiable {
    case images, links, files

    var id: Self { self }
    var title: String { "Recent " + rawValue }

    var icon: String {
        switch self {
        case .images: "image-03"
        case .links: "link-02"
        case .files: "file-02"
        }
    }

    func attachment(in entry: Entry) -> EntryAttachment? {
        switch self {
        case .images: entry.imageAttachments.first
        case .links: entry.displayedRootLink ?? entry.linkAttachment
        case .files: entry.visibleFileAttachments.first
        }
    }

    func entries(in archive: [Entry]) -> [Entry] {
        archive.filter { !$0.isContentHidden && !$0.isTombstone && attachment(in: $0) != nil }.sorted {
            if $0.created_at != $1.created_at { return $0.created_at > $1.created_at }
            return $0.id.uuidString > $1.id.uuidString
        }
    }
}

struct SearchRecentsView: View {
    let kind: SearchRecentKind
    let workspace: SearchWorkspace
    @ObservedObject var corpus: SearchCorpusStore
    let feed: FeedViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var anchor: UUID?
    @State private var opening: Task<Void, Never>?
    @State private var issue: String?
    @State private var openedEntryID: UUID?
    @State private var target: PreparedSearchTarget?
    @State private var photo: SearchRecentPhoto?

    private var entries: [Entry] { kind.entries(in: corpus.indexedEntries()) }

    var body: some View {
        VStack(spacing: 0) {
            DetailHeaderBar(title: kind.title, onBack: { dismiss() })
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let issue { status(issue) }
                    if corpus.refreshFailed {
                        Button("Retry search sync") { Task { await corpus.refreshIfNeeded() } }
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.linkAccent)
                            .frame(minHeight: 44)
                    }
                    if entries.isEmpty {
                        if !corpus.hasCurrentSnapshot && !corpus.refreshFailed {
                            SearchLoadingRows()
                        } else {
                            status(corpus.refreshFailed ? "No saved \(kind.rawValue)" : "No \(kind.rawValue) yet")
                        }
                    }
                    ForEach(entries) { entry in
                        if let attachment = kind.attachment(in: entry) {
                            SearchRecentRow(kind: kind, entry: entry, attachment: attachment) {
                                open(entry)
                            } showPhoto: {
                                open(entry, asPhoto: true)
                            }
                            .id(entry.id)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $anchor, anchor: .top)
            .accessibilityIdentifier("search-recent-list")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Style.Color.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .navigationDestination(item: $openedEntryID) { id in
            if let target, target.entry.id == id {
                SearchResolvedView(target: target, corpus: corpus, feed: feed)
            }
        }
        .fullScreenCover(item: $photo) { photo in
            ImageViewerView(attachments: photo.attachments, initialIndex: 0)
        }
        .onChange(of: openedEntryID) { _, id in
            if id == nil { target = nil }
        }
        .onReceive(corpus.withdrawn) { ids in
            if let photo, ids.contains(photo.id) || ids.contains(photo.rootID) { self.photo = nil }
        }
        .onDisappear { opening?.cancel() }
        .task { await corpus.refreshIfNeeded() }
    }

    private func status(_ text: String) -> some View {
        Text(text).font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Style.Layout.entryContentPadding)
    }

    private func open(_ entry: Entry, asPhoto: Bool = false) {
        guard opening == nil else { return }
        issue = nil
        opening = Task {
            defer { opening = nil }
            do {
                let rootID = entry.root_id ?? entry.id
                let prepared = try await workspace.prepare(entry: entry, rootID: rootID, feed: feed)
                guard !Task.isCancelled else { return }
                guard let prepared else { issue = "Entry unavailable"; return }
                if asPhoto {
                    let attachments = prepared.entry.imageAttachments
                    guard !attachments.isEmpty else { issue = "Photos unavailable"; return }
                    photo = SearchRecentPhoto(id: entry.id, rootID: rootID, attachments: attachments)
                } else {
                    target = prepared
                    openedEntryID = entry.id
                }
            } catch {
                if !Task.isCancelled { issue = "Couldn’t open the entry. Try again." }
            }
        }
    }
}

private struct SearchRecentPhoto: Identifiable {
    let id: UUID
    let rootID: UUID
    let attachments: [EntryAttachment]
}

private struct SearchRecentRow: View {
    let kind: SearchRecentKind
    let entry: Entry
    let attachment: EntryAttachment
    let open: () -> Void
    let showPhoto: () -> Void

    private var caption: String {
        switch kind {
        case .images:
            let count = entry.imageAttachments.count
            return count == 1 ? "Photo" : "\(count) photos"
        case .links: return URL(string: attachment.url)?.host ?? "Link"
        case .files: return attachment.file?.name ?? "Attachment"
        }
    }

    private var title: String {
        let text = SearchDisplay.previewText(for: entry).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? attachment.title ?? caption : text
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Style.Spacing.x3) {
                if kind == .images {
                    Button(action: showPhoto) {
                        tile.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View \(caption.lowercased())")
                    .accessibilityIdentifier("search-recent-photo-preview")
                    details
                } else {
                    Button(action: open) {
                        HStack(spacing: Style.Spacing.x3) {
                            tile.accessibilityHidden(true)
                            text
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("search-recent-entry")
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.vertical, Style.Spacing.x2)
            Divider()
        }
    }

    private var details: some View {
        Button(action: open) { text.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search-recent-entry")
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.base) {
            Text(title)
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.primaryText)
                .lineLimit(2)
            Text([title == caption ? nil : caption, entry.identity?.author.name,
                  Style.Timestamp.relative(for: entry.created_at)].compactMap { $0 }.joined(separator: " · "))
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: Style.Icon.actionHit, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var tile: some View {
        RoundedRectangle(cornerRadius: Style.Spacing.x2)
            .fill(Style.Color.separator.opacity(0.6))
            .overlay {
                switch kind {
                case .images:
                    JournalThumbnail(reference: attachment.url, showsFailure: true)
                case .links:
                    LinkFavicon(faviconURL: URL(string: attachment.url)?.faviconURL, size: 22) {
                        Icon("link-02").foregroundStyle(Style.Color.secondary)
                    }
                case .files:
                    if let file = attachment.file {
                        Icon(FileIcon.name(forKind: file.fileKind, filename: file.name))
                            .foregroundStyle(Style.Color.secondary)
                    }
                }
            }
            .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
            .clipShape(RoundedRectangle(cornerRadius: Style.Spacing.x2))
    }
}

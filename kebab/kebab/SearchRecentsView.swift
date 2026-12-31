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
    @State private var page: SearchRecentPage?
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
        .navigationDestination(item: $page) { origin in
            if let target {
                SearchRecentEntryPager(origin: origin, initial: target, workspace: workspace, corpus: corpus, feed: feed)
            }
        }
        .fullScreenCover(item: $photo) { photo in
            ImageViewerView(attachments: photo.attachments, initialIndex: 0)
        }
        .onChange(of: page) { _, page in
            if page == nil { target = nil }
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
        let ids = entries.map(\.id)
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
                    page = SearchRecentPage(id: entry.id, orderedIDs: ids)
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

nonisolated struct SearchRecentPage: Identifiable, Hashable {
    let id: UUID
    let orderedIDs: [UUID]

    func neighbors(of current: UUID, direction: Int) -> [UUID] {
        guard let position = orderedIDs.firstIndex(of: current) else { return [] }
        if direction > 0 { return Array(orderedIDs.dropFirst(position + 1)) }
        return Array(orderedIDs.prefix(position).reversed())
    }
}

private struct SearchRecentEntryPager: View {
    let origin: SearchRecentPage
    let workspace: SearchWorkspace
    @ObservedObject var corpus: SearchCorpusStore
    let feed: FeedViewModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.partialSheets) private var sheets
    @State private var target: PreparedSearchTarget
    @State private var loading: Task<Void, Never>?
    @State private var failure = false
    @State private var direction = 1

    init(origin: SearchRecentPage, initial: PreparedSearchTarget, workspace: SearchWorkspace,
         corpus: SearchCorpusStore, feed: FeedViewModel) {
        self.origin = origin
        self.workspace = workspace
        self.corpus = corpus
        self.feed = feed
        _target = State(initialValue: initial)
    }

    private func neighbors(_ direction: Int) -> [Entry] {
        origin.neighbors(of: target.entry.id, direction: direction).compactMap { id in
            guard let entry = corpus.indexedEntry(id: id), corpus.canPresent(entryID: id, rootID: entry.root_id ?? id) else {
                return nil
            }
            return entry
        }
    }

    var body: some View {
        let canPage = loading == nil && sheets?.isPresented != true
        ZStack {
            SearchResolvedView(target: target, corpus: corpus, feed: feed)
                .id(target.entry.id)
                .transition(reduceMotion ? .identity : .asymmetric(
                    insertion: .move(edge: direction > 0 ? .trailing : .leading),
                    removal: .move(edge: direction > 0 ? .leading : .trailing)
                ))
        }
        .gesture(SearchNeighborPan(isEnabled: canPage, changePage: openNeighbor))
            .accessibilityActions {
                if !neighbors(-1).isEmpty { Button("Previous entry") { openNeighbor(-1) } }
                if !neighbors(1).isEmpty { Button("Next entry") { openNeighbor(1) } }
            }
            .onDisappear {
                loading?.cancel()
                loading = nil
            }
            .alert("Couldn’t load the neighboring entry", isPresented: $failure) {
                Button("Try again") { openNeighbor(direction) }
                Button("Cancel", role: .cancel) {}
            }
    }

    private func openNeighbor(_ step: Int) {
        guard loading == nil, sheets?.isPresented != true else { return }
        let candidates = neighbors(step)
        guard !candidates.isEmpty else { return }
        direction = step
        loading = Task {
            defer { loading = nil }
            do {
                for entry in candidates {
                    guard !Task.isCancelled else { return }
                    let next = try await workspace.prepare(entry: entry, rootID: entry.root_id ?? entry.id, feed: feed)
                    guard !Task.isCancelled else { return }
                    if let next {
                        withAnimation(Style.Animation.feedback(reduceMotion: reduceMotion)) { target = next }
                        return
                    }
                }
            } catch {
                if !Task.isCancelled { failure = true }
            }
        }
    }
}

private struct SearchNeighborPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let changePage: (Int) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        pan.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard pan.state == .ended else { return }
        let distance = pan.translation(in: nil)
        guard abs(distance.x) >= 44, abs(distance.x) > abs(distance.y) * 1.5 else { return }
        changePage(distance.x < 0 ? 1 : -1)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let window = touch.window else { return false }
            let x = touch.location(in: window).x
            guard x > 24, x < window.bounds.width - 24 else { return false }
            var ancestor = touch.view
            while let view = ancestor {
                if view is UITextView || view is UITextField || view is UISlider { return false }
                if let scroll = view as? UIScrollView, scroll.isScrollEnabled,
                   scroll.alwaysBounceHorizontal || scroll.contentSize.width > scroll.bounds.width + 1 {
                    return false
                }
                ancestor = view.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer && !scroll.alwaysBounceHorizontal &&
                scroll.contentSize.width <= scroll.bounds.width + 1
        }
    }
}

import SwiftUI
import Supabase

// MARK: - Shared display helpers

enum SearchDisplay {

    /// Preview text for an entry with its line structure intact: masked when
    /// hidden, falling back to link title/domain for link-only entries.
    static func previewText(for entry: Entry) -> String {
        if entry.isContentHidden {
            return entry.content.map { $0.isWhitespace ? $0 : "*" }.map(String.init).joined()
        }
        if !entry.content.isEmpty {
            return Markup.plainText(entry.content)
        }
        if let link = entry.linkAttachment {
            return link.title ?? URL(string: link.url)?.host ?? link.url
        }
        if !entry.imageAttachments.isEmpty {
            return "Image"
        }
        if let name = entry.fileAttachments.first?.file?.name {
            return name
        }
        return ""
    }

    /// Snippet text with the actually-matched phrase in a subtly heavier
    /// weight — the only highlight treatment.
    static func attributedSnippet(_ snippet: SearchSnippet, size: CGFloat = 16) -> AttributedString {
        var attributed = AttributedString(snippet.text)
        let count = snippet.text.count
        for range in snippet.highlights {
            guard range.lowerBound >= 0, range.upperBound <= count, !range.isEmpty else { continue }
            let start = attributed.characters.index(attributed.startIndex, offsetBy: range.lowerBound)
            let end = attributed.characters.index(attributed.startIndex, offsetBy: range.upperBound)
            attributed[start..<end].font = Style.Typography.face(size, .medium)
        }
        return attributed
    }
}

// MARK: - Snippet rendering

/// Line-structured snippet renderer. Checklist marker lines ("- [ ] " /
/// "- [x] ") render as real Kebab checkboxes — read-only visual state, never
/// a competing tap target — while every other line stays highlighted text.
/// Non-checklist snippets take the exact single-Text path they always had.
struct SearchSnippetView: View {

    let snippet: SearchSnippet
    /// Cap on rendered source lines (structured) / wrapped lines (plain).
    var maxSourceLines: Int = 4
    /// Wrap allowance per structured line, to keep scanning density.
    var perLineLimit: Int = 2

    private struct Line: Identifiable {
        let id: Int
        let text: String
        let highlights: [Range<Int>]
        /// nil = plain text line; true/false = checklist item state.
        let checked: Bool?

        var isBlank: Bool {
            checked == nil && text.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    var body: some View {
        let lines = Self.parse(snippet)
        if lines.contains(where: { $0.checked != nil }) {
            structured(lines)
        } else {
            Text(SearchDisplay.attributedSnippet(snippet))
                .font(Style.Typography.body())
                .foregroundColor(Style.Color.primaryText)
                .lineSpacing(3)
                .lineLimit(maxSourceLines)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func structured(_ lines: [Line]) -> some View {
        let (shown, truncated) = Self.cap(lines, at: maxSourceLines)
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(shown) { line in
                if line.isBlank {
                    Color.clear
                        .frame(height: 2)
                } else if let checked = line.checked {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: checked ? "checkmark.square" : "square")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(checked ? Style.Color.secondary : Style.Color.primaryText)

                        lineText(line, truncated: truncated && line.id == shown.last?.id)
                            .foregroundColor(checked ? Style.Color.secondary : Style.Color.primaryText)
                            .strikethrough(checked, color: Style.Color.secondary)
                            .lineSpacing(3)
                            .lineLimit(perLineLimit)
                    }
                } else {
                    lineText(line, truncated: truncated && line.id == shown.last?.id)
                        .foregroundColor(Style.Color.primaryText)
                        .lineSpacing(3)
                        .lineLimit(perLineLimit)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lineText(_ line: Line, truncated: Bool) -> Text {
        let text = truncated && !line.text.hasSuffix("…") ? line.text + " …" : line.text
        return Text(SearchDisplay.attributedSnippet(
            SearchSnippet(text: text, highlights: line.highlights)
        ))
        .font(Style.Typography.body())
    }

    /// Splits the snippet into lines, mapping global highlight offsets into
    /// per-line local ranges and stripping `Markup.plainText`'s checklist
    /// markers (highlights that fell inside a marker are dropped, never
    /// misdrawn).
    private static func parse(_ snippet: SearchSnippet) -> [Line] {
        var lines: [Line] = []
        var offset = 0
        var id = 0
        for raw in snippet.text.components(separatedBy: "\n") {
            let lineStart = offset
            let lineEnd = offset + raw.count
            offset = lineEnd + 1

            var text = raw
            var local = snippet.highlights.compactMap { range -> Range<Int>? in
                let lower = max(range.lowerBound, lineStart) - lineStart
                let upper = min(range.upperBound, lineEnd) - lineStart
                return lower < upper ? lower..<upper : nil
            }

            // The engine's lead-in ellipsis can sit in front of the first
            // line's marker; look through it so the item still renders.
            var probe = text
            var prefixLength = 0
            if probe.hasPrefix("… "), Self.checklistMarker(of: String(probe.dropFirst(2))) != nil {
                probe = String(probe.dropFirst(2))
                prefixLength = 2
            }

            var checked: Bool?
            if let marker = Self.checklistMarker(of: probe) {
                checked = marker == Markup.plainCheckedMarker
                let drop = prefixLength + marker.count
                text = String(text.dropFirst(drop))
                local = local.compactMap { range -> Range<Int>? in
                    let lower = max(0, range.lowerBound - drop)
                    let upper = range.upperBound - drop
                    return lower < upper ? lower..<upper : nil
                }
            }

            lines.append(Line(id: id, text: text, highlights: local, checked: checked))
            id += 1
        }
        return lines
    }

    private static func checklistMarker(of line: String) -> String? {
        [Markup.plainUncheckedMarker, Markup.plainCheckedMarker].first { line.hasPrefix($0) }
    }

    /// Caps content lines (blank lines render as spacing but don't count).
    private static func cap(_ lines: [Line], at limit: Int) -> ([Line], truncated: Bool) {
        var shown: [Line] = []
        var contentCount = 0
        for line in lines {
            if line.isBlank {
                if !shown.isEmpty && contentCount < limit {
                    shown.append(line)
                }
                continue
            }
            guard contentCount < limit else {
                // Trim any trailing blank spacer before reporting truncation.
                while shown.last?.isBlank == true { shown.removeLast() }
                return (shown, true)
            }
            shown.append(line)
            contentCount += 1
        }
        while shown.last?.isBlank == true { shown.removeLast() }
        return (shown, false)
    }
}

struct SearchMatchRow: View {
    let item: SearchResultItem
    let showsParent: Bool
    let action: () -> Void

    private var byline: String {
        var parts = [item.isComment ? "Reply" : nil, item.authorName].compactMap { $0 }
        parts.append(Style.Timestamp.relative(for: item.entry.created_at))
        return parts.joined(separator: " · ")
    }

    private var parentLine: String? {
        guard showsParent, let root = item.root else { return nil }
        return SearchDisplay.previewText(for: root).split(whereSeparator: \.isNewline).first
            .map { "In " + String($0.prefix(110)) }
    }

    private var thumbnail: String? { item.entry.imageAttachments.first?.url }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Style.Spacing.x3) {
                VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                    if item.isComment || item.authorName != nil {
                        Text(byline).font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                    }
                    SearchSnippetView(snippet: item.snippet, maxSourceLines: 4, perLineLimit: 2)
                    if let parentLine {
                        Text(parentLine).font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.secondary)
                            .lineLimit(2)
                    }
                    metadata
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let thumbnail {
                    JournalThumbnail(reference: thumbnail)
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: Style.Spacing.x2))
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Style.Icon.actionHit, alignment: .leading)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.vertical, Style.Spacing.x3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search-result-match")
    }

    @ViewBuilder
    private var metadata: some View {
        let mediaLabel = item.sourceLabel ?? (item.entry.imageAttachments.isEmpty ? nil : "Photo")
        let date = item.isComment || item.authorName != nil ? nil : Style.Timestamp.relative(for: item.entry.created_at)
        let detail = [item.collectionName, mediaLabel, date].compactMap { $0 }.joined(separator: " · ")
        if !detail.isEmpty {
            Text(detail)
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
                .lineLimit(2)
        }
    }
}

struct SearchLoadingRows: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3) { _ in
                VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                    Capsule().fill(Style.Color.separator).frame(width: 72, height: 8)
                    Capsule().fill(Style.Color.separator).frame(maxWidth: 200).frame(height: 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.vertical, Style.Spacing.x4)
                Divider()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading entries")
    }
}
/// A shared result is an index hint. Resolve it using the current session
/// before presenting the entry or comment, with the existing exact route.
struct SearchEntryDestination: View {
    let entry: Entry
    let rootID: UUID
    let feedViewModel: FeedViewModel

    @EnvironmentObject private var corpus: SearchCorpusStore
    @State private var authorizedEntry: Entry?
    @State private var unavailable = false

    var body: some View {
        Group {
            if entry.share_context_id == nil {
                content(entry)
            } else if let authorizedEntry {
                content(authorizedEntry)
            } else if unavailable {
                Text("Entry unavailable")
                    .font(Style.Typography.body())
                    .foregroundStyle(Style.Color.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Style.Color.background)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Style.Color.background)
            }
        }
        .task(id: entry.id) { await authorizeSharedEntry() }
    }

    @ViewBuilder
    private func content(_ row: Entry) -> some View {
        if row.parent_id == nil {
            EntryDetailView(entry: row, feedViewModel: feedViewModel)
        } else {
            CommentDetailView(comment: row, rootId: rootID, feedViewModel: feedViewModel)
        }
    }

    private func authorizeSharedEntry() async {
        guard let context = entry.share_context_id, let repository = feedViewModel.multiplayer,
              let owner = feedViewModel.currentUserId else { return }
        do {
            let visible = try await repository.isVisibleInSearch(context, viewer: owner)
            let current = visible ? try await feedViewModel.authorizedEntry(id: entry.id) : nil
            let root = current?.parent_id != nil ? try await feedViewModel.authorizedEntry(id: rootID) : current
            guard !Task.isCancelled, repository.supabase.auth.currentSession?.user.id == owner else { return }
            if let current, let root, !current.isTombstone, !current.isContentHidden,
               !root.isTombstone, !root.isContentHidden, current.share_context_id == context {
                authorizedEntry = current
            } else {
                unavailable = true
                if !visible { _ = corpus.invalidateSharedThread(rootID) }
                else { corpus.markStale() }
            }
        } catch {
            if !Task.isCancelled { unavailable = true }
        }
    }
}

import SwiftUI

struct EntryRowView: View {

    let entry: Entry
    var feedViewModel: FeedViewModel?
    /// When false the resurface button is hidden (collection context).
    var showResurface: Bool = true
    /// When false the bottom hairline is omitted — the newest (last) entry in a
    /// feed list sits flush above the composer with no stray line. Kept true for
    /// a sole entry, which rests at the top of the screen and needs closure.
    var showBottomSeparator: Bool = true
    struct FeedExpansion {
        let isExpanded: Bool
        let expand: () -> Void
    }
    var feedExpansion: FeedExpansion?
    var onResultActivated: (() -> Void)?
    var onMoreTapped: (() -> Void)?
    var onResurfaceTapped: (() -> Void)?
    /// Tapping the warning glyph on a pending entry that permanently failed
    /// to sync (Retry / Discard alert lives in the host).
    var onPendingWarningTapped: (() -> Void)? = nil
    /// Passed through to EntryDetailView when the entry is opened from collection context.
    var onRemoveFromCollection: (() async -> Void)? = nil
    /// Post-capture settling: a brief surface emphasis so the eye lands on
    /// the thing just saved. A receipt, not a celebration.
    var isSettling: Bool = false
    /// This entry's reminder, if it has one. Scheduled reminders render the
    /// quiet clock affordance; a fired one the user hasn't returned to
    /// renders the unread treatment instead. nil renders exactly as before.
    var reminder: EntryReminder? = nil
    /// False when the OS won't deliver — the affordance says so rather than
    /// implying a reminder that can't arrive.
    var remindersCanDeliver: Bool = true
    var onReminderTapped: (() -> Void)? = nil
    /// True only in the All scope: the entry's most specific collection home
    /// renders quietly in the bottom-right metadata area. Collection scopes
    /// already carry that context and pass false.
    var showsCollectionProvenance: Bool = false
    var onCollectionTapped: (() -> Void)?
    var opensFromSearch = false

    // Feed-only long-body collapsing (~8 rendered lines). Expansion is
    // ephemeral by design: @State dies with the row, so a genuine feed
    // reconstruction returns to collapsed. Attachments never count toward
    // the threshold — only the body content collapses.
    private static let collapseLineLimit = 8
    @State private var locallyExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var unreadMeaningfulActivity = 0
    var lastMeaningfulActivity: Date?
    var reminderResurfacedAt: Date?

    private var isBodyExpanded: Bool { feedExpansion?.isExpanded ?? locallyExpanded }

    /// Measured natural heights of the body at full length and at the
    /// collapse cap — a rendered-size decision, not a character count.
    @State private var fullBodyHeight: CGFloat = 0
    @State private var cappedBodyHeight: CGFloat = 0

    private var reminderLifecycle: EntryReminder.Lifecycle? {
        reminder?.lifecycle()
    }

    /// Fired but not yet revisited: the row carries the unread mark instead
    /// of any language implying the reminder is still pending.
    private var isReminderUnread: Bool {
        reminderLifecycle == .firedUnread
    }

    private var displayContent: String {
        if entry.isContentHidden {
            return entry.content.map { char in
                char.isWhitespace ? char : "*"
            }.map(String.init).joined()
        } else {
            return entry.content
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 16)

            entryContent

            Color.clear
                .frame(height: 16)

            if showBottomSeparator {
                bottomSeparator
            }
        }
        .background(rowBackground)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: isSettling)
        .animation(.easeOut(duration: 0.45), value: isReminderUnread)
    }

    /// The post-capture receipt wins while it runs; the unread reminder
    /// highlight is a lighter, longer-lived version of the same surface —
    /// "this came back for you", never selection or alarm.
    private var rowBackground: SwiftUI.Color {
        if isSettling { return Style.Color.composerBackground }
        if isReminderUnread { return Style.Color.composerBackground.opacity(0.5) }
        return SwiftUI.Color.clear
    }

    private var hasLinkCard: Bool {
        entry.displayedRootLink != nil && !entry.isContentHidden
    }

    private var entryContent: some View {
        ZStack(alignment: .leading) {
            // Pending entries have no server thread yet — no detail navigation.
            if let feedViewModel = feedViewModel, !entry.isPending {
                NavigationLink(destination: EntryRootDestination(
                    entry: entry, feedViewModel: feedViewModel, opensFromSearch: opensFromSearch,
                    onRemoveFromCollection: onRemoveFromCollection
                )) {
                    Color.clear
                        .contentShape(Rectangle())
                }
                .simultaneousGesture(TapGesture().onEnded {
                    LatencyDiagnostics.mark(.feedInputAccepted, since: LatencyDiagnostics.launchStart)
                    onResultActivated?()
                })
            }

            EntryProfileRail(entry: entry) { insets in
                if !entry.isTombstone, !entry.isContentHidden {
                    if let reminderResurfacedAt {
                        TimelineView(.periodic(from: reminderResurfacedAt, by: 60)) { timeline in
                            if ReminderFeedCue.isVisible(dueAt: reminderResurfacedAt, now: timeline.date) {
                                SharedActivityOverlineView(state: .reminder, now: timeline.date)
                            } else {
                                sharedActivityOverline(now: timeline.date)
                            }
                        }
                    } else if let lastMeaningfulActivity {
                        TimelineView(.periodic(from: lastMeaningfulActivity, by: 60)) { timeline in
                            sharedActivityOverline(now: timeline.date)
                        }
                    } else {
                        sharedActivityOverline(now: .now)
                    }
                }
                headerRow
                    // zIndex(1) ensures the header's extended tap area sits above the card
                    // in hit-testing order when a link-only entry has no text buffer below it.
                    .zIndex(1)

                Color.clear
                    .frame(height: 4)

                let hasImages = !entry.imageAttachments.isEmpty && !entry.isContentHidden
                let files = entry.visibleFileAttachments
                let hasFiles = !files.isEmpty

                if entry.isTombstone {
                    MultiplayerTombstoneLabel(entry: entry, repository: feedViewModel?.multiplayer, title: "Entry deleted")
                        .font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                    Color.clear.frame(height: 12)
                } else if !entry.content.isEmpty {
                    contentText

                    if markup?.isPlain != false { bodyToggle }

                    if !hasImages && !hasFiles && hasLinkCard {
                        Color.clear.frame(height: Style.Spacing.x2)
                    }
                }

                EntryMediaStack(entry: entry, insets: insets, lastRunSpacing: hasLinkCard ? nil : 0)

                if let link = entry.displayedRootLink, !entry.isContentHidden {
                    SourceCardView(attachment: link, footerOnlyOpensLink: true)
                }

                // Rendered identically from the moment of posting so promotion
                // never changes the row's height (the post-submit jiggle).
                // Only interactivity waits for the server row to exist.
                EntryReactionChips(entry: entry, showsActions: !entry.isTombstone || entry.content.isEmpty)
                actionRow
                    .allowsHitTesting(!entry.isPending)

                if showsCollectionProvenance, let provenance = entry.collection_name {
                    collectionProvenance(provenance)
                }
            }
        }
    }

    private func collectionProvenance(_ name: String) -> some View {
        let label = Text(name.collectionDisplayName)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .lineLimit(1)
            .frame(minHeight: 24)
        return Group {
            if let onCollectionTapped {
                Button(action: onCollectionTapped) {
                    label.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityHint("Opens this collection")
                .accessibilityIdentifier("entry-collection")
            } else {
                label.allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 8)
    }

    private var bottomSeparator: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func sharedActivityOverline(now: Date) -> some View {
        if entry.share_context_id != nil, let state = SharedActivityOverline.state(
            unread: unreadMeaningfulActivity, latest: lastMeaningfulActivity, now: now
        ) {
            SharedActivityOverlineView(state: state, now: now)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            VStack(alignment: .leading, spacing: 2) {
                EntryIdentityHeader(entry: entry, relativeTime: true)
                    .allowsHitTesting(false)
                EntryReminderMetadata(reminder: reminder, canDeliver: remindersCanDeliver, onTap: onReminderTapped)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Pending mark: clock while waiting to sync; tappable warning if
            // the server permanently rejected it. "Indicate the exception,
            // never the mode" — synced entries show nothing.
            if entry.isPending {
                if entry.pendingFailed {
                    Button {
                        onPendingWarningTapped?()
                    } label: {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Style.Color.destructive)
                    }
                    .accessibilityLabel("Review sync issue")
                    .buttonStyle(.plain)
                    .padding(8)
                    .contentShape(Rectangle())
                    .padding(-8)
                } else {
                    Image(systemName: "clock")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Style.Color.secondary)
                        .padding(.leading, 2)
                }
            }

            // Rendered identically while pending so promotion causes no
            // pop-in; interactivity waits for the server row (its menu's
            // actions all need it to exist).
            Button {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                onMoreTapped?()
            } label: {
                EntryMoreGlyph()
            }
            // Expand the hit-test region by 10 pt in each direction without touching layout:
            // .padding(10) enlarges the frame that contentShape registers against, then
            // .padding(-10) shrinks the layout contribution back to the icon's natural size.
            .padding(10)
            .contentShape(Rectangle())
            .padding(-10)
            .allowsHitTesting(!entry.isPending)
        }
    }

    /// nil for hidden bodies: masked text is never read as markup.
    private var markup: Markup.Document? {
        entry.isContentHidden ? nil : MarkupCache.document(entry.content)
    }

    /// The body as one Text: plain thoughts and masked bodies exactly as
    /// typed, inline styles when there are any.
    private var bodyTextView: Text {
        if let markup, markup.hasInlineStyles {
            return Text(MarkupText.attributed(entry.content))
        }
        return Text(displayContent)
    }

    @ViewBuilder
    private var contentText: some View {
        if let markup, !markup.isPlain {
            PostedRichBody(
                document: markup,
                sourceLength: entry.content.count,
                feedExpansion: feedExpansion
            ) { blocks in
                if markup.hasLists { listContent(blocks) }
                else { styledText }
            }
        } else if isCollapseCandidate {
            VerticalReveal(isExpanded: isBodyExpanded, collapsedHeight: cappedBodyHeight) {
                styledText.lineLimit(Self.collapseLineLimit)
            } content: {
                styledText.lineLimit(nil)
            }
            .background { bodyMeasurementTwins }
        } else {
            styledText.lineLimit(nil)
        }
    }

    private var styledText: some View {
        bodyTextView
            .font(Style.Typography.body())
            .foregroundColor(Style.Color.primaryText)
            .lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
    }

    // MARK: - Long-body collapsing

    /// Cheap gate ahead of measurement: at 16pt body type on common widths a
    /// body needs well over 200 characters (or more hard lines than the cap)
    /// before it can reach ~8 rendered lines.
    private var isCollapseCandidate: Bool {
        displayContent.count > 200
            || displayContent.components(separatedBy: "\n").count > Self.collapseLineLimit
    }

    /// Invisible twins of the body at full length and at the collapse cap,
    /// laid out at the same width as the visible text. Their height delta is
    /// the truncation decision — rendered size, not character count.
    private var bodyMeasurementTwins: some View {
        ZStack(alignment: .topLeading) {
            measurementText(lineLimit: nil)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    fullBodyHeight = $0
                }
            measurementText(lineLimit: Self.collapseLineLimit)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    cappedBodyHeight = $0
                }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private func measurementText(lineLimit: Int?) -> some View {
        bodyTextView
            .font(Style.Typography.body())
            .lineSpacing(4)
            .lineLimit(lineLimit)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Whether the body genuinely overflows the collapsed presentation.
    private var bodyOverflowsCollapse: Bool {
        isCollapseCandidate && fullBodyHeight > cappedBodyHeight + 1
    }

    /// Animate the layout beneath this row while keeping the feed offset fixed.
    @ViewBuilder
    private var bodyToggle: some View {
        if isCollapseCandidate {
            VerticalReveal(isExpanded: !isBodyExpanded && bodyOverflowsCollapse || isBodyExpanded && feedExpansion == nil,
                           animationTrigger: isBodyExpanded) {
                expansionButton
            }
        }
    }

    private var expansionButton: some View {
        Button {
            if let feedExpansion { feedExpansion.expand() }
            else { locallyExpanded.toggle() }
        } label: {
            Text(isBodyExpanded ? "Show less" : "Show more")
                .font(Style.Typography.meta())
                .foregroundColor(Style.Color.secondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }

    // List bodies render directly in the feed, with checklist items tappable —
    // no detail-screen round trip to check an item. Toggling needs the server
    // row; pending lists sync in under a second online.
    @ViewBuilder
    private func listContent(_ blocks: [Markup.Block]) -> some View {
        if entry.share_context_id != nil, let store = feedViewModel?.sharedChecklist {
            SharedChecklistBlocks(entry: entry, blocks: blocks, hitArea: .label, store: store)
        } else {
            MarkupBlocksView(
                blocks: blocks,
                checklistHitArea: .label,
                allowsChecklistToggle: !entry.isPending && entry.user_id == feedViewModel?.currentUserId,
                onToggleChecklistItem: { lineIndex in
                    feedViewModel?.toggleChecklistItem(entry: entry, lineIndex: lineIndex)
                }
            )
        }
    }

    private var actionRow: some View {
        EntryRootActionRow(
            entry: entry,
            feedViewModel: feedViewModel,
            commentCount: entry.comment_count ?? 0,
            showResurface: showResurface,
            onResultActivated: onResultActivated,
            onResurfaceTapped: onResurfaceTapped,
            opensFromSearch: opensFromSearch
        )
    }
}

nonisolated enum SharedActivityOverline: Equatable {
    case unread(Int)
    case active(Date)
    case lastActive(Date)
    case reminder

    static func state(unread: Int, latest: Date?, now: Date) -> Self? {
        if let latest {
            let age = now.timeIntervalSince(latest)
            guard age <= 604_800 else { return nil }
            if unread > 0 { return .unread(unread) }
            return age <= 86_400 ? .active(latest) : .lastActive(latest)
        }
        return unread > 0 ? .unread(unread) : nil
    }
}

private struct SharedActivityOverlineView: View {
    let state: SharedActivityOverline
    var now = Date.now

    private var title: String {
        switch state {
        case .reminder: "Reminder due"
        case .unread(let count): "New activity · \(count)"
        case .active(let date): "Active · \(Style.Timestamp.relative(for: date, relativeTo: now))"
        case .lastActive(let date): "Last active · \(Style.Timestamp.relative(for: date, relativeTo: now))"
        }
    }

    var body: some View {
        HStack(spacing: Style.Spacing.base) {
            Icon(state == .reminder ? "clock-01" : "trending-up", glyphSize: 14, gridSize: 14)
                .accessibilityHidden(true)
            Text(title)
                .font(Style.Typography.meta().weight(.medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(state == .reminder ? "reminder-feed-overline" : "shared-entry-activity-overline")
        .foregroundStyle(Style.Color.activityAccent)
        .padding(.bottom, 2)
    }
}

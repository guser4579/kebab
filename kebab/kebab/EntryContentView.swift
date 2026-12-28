//
//  EntryContentView.swift
//  kebab
//

import SwiftUI

/// The root Entry's content block — meta row (absolute timestamp, resurface/
/// fire counters, optional ellipsis), checklist-aware body, image strip, link
/// card, optional root action row, and the thread comment counter.
///
/// One presentation, two hosts: `EntryDetailView` (fully interactive) and the
/// thread spine in `CommentDetailView` (contextual display — no ellipsis, no
/// action row, checklist toggles still live). Purely presentational: every
/// mutation is a closure the host owns.
struct EntryContentView: View {

    let entry: Entry
    /// Total thread comment count; hidden when zero.
    let commentCount: Int
    /// True when the entry is rendered as *context* beside the thread gutter
    /// (the root shown above a focal comment): content sits in the shared
    /// gutter column. False renders the full-width plane — the normal entry,
    /// and the focal entry on its own detail screen.
    var isThreaded: Bool = false
    var showsEllipsis: Bool = true
    var showsActionRow: Bool = true
    var showResurface: Bool = true
    /// The entry's reminder, when it has a scheduled one. Rendered as quiet
    /// meta beside the timestamp; nil renders exactly as before.
    var reminder: EntryReminder? = nil
    var remindersCanDeliver: Bool = true
    var onReminderTapped: (() -> Void)? = nil
    var onMoreTapped: (() -> Void)? = nil
    var onResurfaceTapped: (() -> Void)? = nil
    var sharingViewModel: FeedViewModel? = nil
    /// Called with the pre-toggle entry snapshot and the tapped checklist
    /// line index; the host owns the optimistic patch and rollback.
    var onToggleChecklistItem: ((Entry, Int) -> Void)? = nil

    private var displayContent: String {
        if entry.isContentHidden {
            return entry.content.map { char in
                char.isWhitespace ? char : "*"
            }.map(String.init).joined()
        } else {
            return entry.content
        }
    }

    private var hasLinkCard: Bool {
        entry.linkAttachment != nil && !entry.isContentHidden
    }

    var body: some View {
        EntryProfileRail(entry: entry) {
            VStack(alignment: .leading, spacing: 0) {
                headerRow

                Color.clear
                    .frame(height: 4)

                let hasImages = !entry.imageAttachments.isEmpty
                    && !entry.isContentHidden
                let files = entry.visibleFileAttachments
                let hasFiles = !files.isEmpty

                if entry.isTombstone {
                    MultiplayerTombstoneLabel(entry: entry, repository: sharingViewModel?.multiplayer, title: "Entry deleted")
                        .font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                } else if !entry.content.isEmpty {
                    contentText

                    Color.clear
                        .frame(height: (hasLinkCard || hasImages || hasFiles) ? 8 : 12)
                }

                if hasImages {
                    EntryImageStripView(attachments: entry.imageAttachments)

                    Color.clear
                        .frame(height: 12)
                }

                if hasFiles {
                    EntryFilesView(attachments: files)

                    Color.clear
                        .frame(height: 12)
                }

                if let link = entry.linkAttachment, !entry.isContentHidden {
                    SourceCardView(attachment: link)

                    Color.clear
                        .frame(height: 12)
                }

                if entry.content.isEmpty && !hasLinkCard && !hasImages && !hasFiles {
                    Color.clear
                        .frame(height: 12)
                }

                if showsActionRow {
                    EntryRootActionRow(
                        entry: entry,
                        feedViewModel: sharingViewModel,
                        includeChat: false,
                        showResurface: showResurface,
                        onResurfaceTapped: onResurfaceTapped
                    )

                    Color.clear
                        .frame(height: 8)
                }

                commentCounter
            }
        }
        .padding(.leading, isThreaded ? ThreadRailOverlay.contentLeading : Style.Layout.entryContentPadding)
        .padding(.trailing, Style.Layout.entryContentPadding)
    }

    @ViewBuilder
    private var commentCounter: some View {
        if commentCount > 0 {
            Text(commentCount == 1 ? "1 comment" : "\(commentCount) comments")
                .font(Style.Typography.face(16))
                .foregroundColor(Style.Color.secondary)
                .frame(height: 24, alignment: .leading)
                .allowsHitTesting(false)
        }
    }

    private var headerRow: some View {
        HStack {
            // Passive meta is non-interactive, so a host that backs this view
            // with a NavigationLink (the thread spine's root) receives the
            // taps; the reminder affordance and ellipsis stay live targets.
            EntryIdentityHeader(entry: entry)
                .allowsHitTesting(false)

            if entry.resurface_count > 0 {
                HStack(spacing: 0) {
                    Icon("refresh-04", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.resurface)

                    Text("\(entry.resurface_count)")
                        .font(Style.Typography.meta())
                        .foregroundColor(Style.Color.resurface)
                }
                .padding(.leading, 2)
                .allowsHitTesting(false)
            }

            if let reminder, reminder.lifecycle() == .scheduled {
                ReminderAffordanceView(
                    reminder: reminder,
                    canDeliver: remindersCanDeliver,
                    onTap: onReminderTapped
                )
                .padding(.leading, 2)
                .layoutPriority(1)
            }

            Spacer(minLength: 0)

            if showsEllipsis {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    onMoreTapped?()
                } label: {
                    Icon("ellipsis", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                }
            }
        }
        // The meta line is a constant 24pt tall whether or not the ellipsis
        // (a 24pt icon grid) is present, so the thread node — placed at a
        // fixed 28pt centerline — stays optically locked to the timestamp.
        // No-op wherever the ellipsis already sets the height.
        .frame(minHeight: 24)
    }

    /// nil for hidden bodies: masked text is never read as markup.
    private var markup: Markup.Document? {
        entry.isContentHidden ? nil : MarkupCache.document(entry.content)
    }

    @ViewBuilder
    private var contentText: some View {
        if let markup, markup.hasLists {
            if entry.share_context_id != nil, let store = sharingViewModel?.sharedChecklist {
                SharedChecklistBlocks(entry: entry, blocks: markup.blocks, store: store)
            } else {
                MarkupBlocksView(
                    blocks: markup.blocks,
                    allowsChecklistToggle: onToggleChecklistItem != nil &&
                        entry.user_id == sharingViewModel?.currentUserId,
                    onToggleChecklistItem: { onToggleChecklistItem?(entry, $0) }
                )
            }
        } else {
            bodyTextView
                .font(Style.Typography.body())
                .foregroundColor(Style.Color.primaryText)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Non-interactive: taps pass through to a host's background
                // NavigationLink (the thread spine's root).
                .allowsHitTesting(false)
        }
    }

    /// Plain thoughts and masked bodies exactly as typed; inline styles when
    /// there are any.
    private var bodyTextView: Text {
        if let markup, markup.hasInlineStyles {
            return Text(MarkupText.attributed(entry.content))
        }
        return Text(displayContent)
    }
}

//
//  EntryContentView.swift
//  kebab
//

import SwiftUI

/// The root entry's byline, checklist-aware body, media, and inline actions.
///
/// One presentation, two hosts: `EntryDetailView` (fully interactive) and the
/// thread spine in `CommentDetailView` (context with a link to the full
/// entry and interactive checklists). Purely presentational: every
/// mutation is a closure the host owns.
struct EntryContentView: View {

    let entry: Entry
    /// Total thread comment count; hidden when zero.
    let commentCount: Int
    var showsEllipsis: Bool = true
    var showsEntryActions: Bool = true
    var inHistory: Bool = false
    var showResurface: Bool = true
    /// The entry's reminder, when it has a scheduled one. Rendered as quiet
    /// metadata below the author line.
    var reminder: EntryReminder? = nil
    var remindersCanDeliver: Bool = true
    var onReminderTapped: (() -> Void)? = nil
    var onMoreTapped: (() -> Void)? = nil
    var onResurfaceTapped: (() -> Void)? = nil
    var onCommentTapped: (() -> Void)? = nil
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
        EntryProfileRail(entry: entry, inThread: inHistory) {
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

                EntryRootActionRow(
                    entry: entry,
                    feedViewModel: sharingViewModel,
                    commentCount: commentCount,
                    showResurface: showsEntryActions && showResurface,
                    showShare: showsEntryActions,
                    onResurfaceTapped: showsEntryActions ? onResurfaceTapped : nil,
                    onCommentTapped: onCommentTapped
                )
            }
        }
        .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            VStack(alignment: .leading, spacing: 2) {
                EntryIdentityHeader(entry: entry, relativeTime: true)
                    .allowsHitTesting(false)
                EntryReminderMetadata(reminder: reminder, canDeliver: remindersCanDeliver, onTap: onReminderTapped)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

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
        .frame(minHeight: 24)
    }

    /// nil for hidden bodies: masked text is never read as markup.
    private var markup: Markup.Document? {
        entry.isContentHidden ? nil : MarkupCache.document(entry.content)
    }

    @ViewBuilder
    private var contentText: some View {
        if let markup, !markup.isPlain {
            PostedRichBody(document: markup, sourceLength: entry.content.count) { blocks in
                if markup.hasLists {
                    if entry.share_context_id != nil, let store = sharingViewModel?.sharedChecklist {
                        SharedChecklistBlocks(entry: entry, blocks: blocks, store: store)
                    } else {
                        MarkupBlocksView(
                            blocks: blocks,
                            allowsChecklistToggle: onToggleChecklistItem != nil &&
                                entry.user_id == sharingViewModel?.currentUserId,
                            onToggleChecklistItem: { onToggleChecklistItem?(entry, $0) }
                        )
                    }
                } else {
                    styledText
                }
            }
        } else {
            styledText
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

    /// Plain thoughts and masked bodies exactly as typed; inline styles when
    /// there are any.
    private var bodyTextView: Text {
        if let markup, markup.hasInlineStyles {
            return Text(MarkupText.attributed(entry.content))
        }
        return Text(displayContent)
    }
}

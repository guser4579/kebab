//
//  CommentRowView.swift
//  kebab
//

import SwiftUI

enum ReplyDelivery {
    case sending
    case saved(retry: () -> Void)
}

struct CommentRowView: View {

    let comment: Entry
    var feedViewModel: FeedViewModel?
    var rootId: UUID?
    var snapshot: FeedViewModel.LocalThread? = nil
    var subtreeCount: Int = 0
    var showsReplyAffordance: Bool = true
    var inHistory = false
    var delivery: ReplyDelivery? = nil
    var onMoreTapped: (() -> Void)?
    var onReplyTapped: (() -> Void)? = nil

    private var displayContent: String {
        if comment.isTombstone { return "Comment deleted" }
        if comment.isContentHidden {
            return comment.content.map { char in
                char.isWhitespace ? char : "*"
            }.map(String.init).joined()
        } else {
            return comment.content
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 16)

            ZStack(alignment: .leading) {
                if delivery == nil, let feedViewModel, let rootId {
                    NavigationLink(destination: detail(rootId: rootId, feedViewModel: feedViewModel)) {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                }

                EntryProfileRail(entry: comment, inThread: inHistory) { insets in
                    headerRow

                    Color.clear
                        .frame(height: 4)

                    contentText
                    let showsMedia = !comment.isContentHidden && !comment.isTombstone
                    let preservesMediaGap = delivery != nil || comment.linkAttachment != nil
                    if showsMedia {
                        EntryMediaStack(entry: comment, insets: insets, spacing: Style.Spacing.x2,
                                        bodyToFilesSpacing: 0, lastRunSpacing: preservesMediaGap ? nil : 0)
                        if let link = comment.linkAttachment {
                            SourceCardView(attachment: link)
                                .padding(.top, Style.Spacing.x2)
                        }
                    }

                    if delivery == nil {
                        let hasMedia = !comment.imageAttachments.isEmpty || !comment.visibleFileAttachments.isEmpty
                        let mediaGap = showsMedia && hasMedia && !preservesMediaGap ? Style.Spacing.x2 : 0
                        let actionGap = showsReplyAffordance ? Style.Spacing.x3 : 0
                        EntryReactionChips(entry: comment, emptyGap: mediaGap + actionGap)
                    }

                    if showsReplyAffordance {
                        if delivery != nil { Color.clear.frame(height: Style.Spacing.x3) }
                        actionRow
                    }
                }
            }

            Color.clear
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            EntryIdentityHeader(entry: comment, relativeTime: true)
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, alignment: .leading)

            if delivery == nil, !comment.isTombstone &&
                (comment.share_context_id == nil || comment.user_id == feedViewModel?.currentUserId) {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    onMoreTapped?()
                } label: {
                    EntryMoreGlyph()
                }
                .accessibilityLabel("More comment actions")
                .padding(10)
                .contentShape(Rectangle())
                .padding(-10)
            }
        }
    }

    @ViewBuilder
    private var contentText: some View {
        if comment.isTombstone {
            MultiplayerTombstoneLabel(entry: comment, repository: feedViewModel?.multiplayer, title: "Comment deleted")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
        } else {
            FormattedCommentBody(entry: comment, maskedText: displayContent, feedViewModel: feedViewModel)
        }
    }

    private var actionRow: some View {
        Group {
            switch delivery {
            case .sending:
                Text("Sending…")
            case let .saved(retry):
                HStack(spacing: Style.Spacing.x2) {
                    Text("Saved on this device")
                    Button("Retry", action: retry)
                        .foregroundStyle(Style.Color.linkAccent)
                        .accessibilityHint("Send this saved reply")
                }
            case nil:
                HStack(spacing: Style.Spacing.x4) {
                    commentActionLink
                    AddEntryReactionButton(entry: comment)
                }
            }
        }
        .font(Style.Typography.meta())
        .foregroundStyle(Style.Color.secondary)
        .frame(minHeight: 24, alignment: .leading)
    }

    @ViewBuilder
    private var commentActionLink: some View {
        if let onReplyTapped {
            Button(action: onReplyTapped) {
                EntryActionGlyph(icon: "message-circle", count: subtreeCount)
            }
            .commentAction(count: subtreeCount, label: "Add comment")
            .disabled(comment.isTombstone)
        } else if let feedViewModel, let rootId {
            NavigationLink(destination: detail(rootId: rootId, feedViewModel: feedViewModel)) {
                EntryActionGlyph(icon: "message-circle", count: subtreeCount)
            }
            .commentAction(count: subtreeCount, label: "Open comment")
        }
    }

    private func detail(rootId: UUID, feedViewModel: FeedViewModel) -> CommentDetailView {
        CommentDetailView(comment: comment, rootId: rootId, feedViewModel: feedViewModel, snapshot: snapshot)
    }
}

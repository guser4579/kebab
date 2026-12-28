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
    var subtreeCount: Int = 0
    /// False for ancestor rows in the thread spine: their conversation is
    /// already on screen, so the row carries no reply affordance, no
    /// counter, and no navigation — content and the ellipsis menu only.
    var showsReplyAffordance: Bool = true
    var delivery: ReplyDelivery? = nil
    var onMoreTapped: (() -> Void)?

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
                    NavigationLink(destination: CommentDetailView(
                        comment: comment,
                        rootId: rootId,
                        feedViewModel: feedViewModel
                    )) {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                }

                EntryProfileRail(entry: comment, inThread: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        headerRow

                        Color.clear
                            .frame(height: 4)

                        contentText

                        if showsReplyAffordance {
                            Color.clear
                                .frame(height: 12)

                            actionRow
                        }
                    }
                }
            }
            .padding(.leading, ThreadRailGeometry.leading(depth: comment.depth))
            .padding(.trailing, Style.Layout.entryContentPadding)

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
                    Icon("ellipsis", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                }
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
                commentActionLink
            }
        }
        .font(Style.Typography.meta())
        .foregroundStyle(Style.Color.secondary)
        .frame(minHeight: 24, alignment: .leading)
    }

    @ViewBuilder
    private var commentActionLink: some View {
        if let feedViewModel, let rootId {
            NavigationLink(destination: CommentDetailView(comment: comment, rootId: rootId, feedViewModel: feedViewModel)) {
                EntryActionGlyph(icon: "message-circle", count: subtreeCount)
            }
            .commentAction(count: subtreeCount, label: "Open comment")
        }
    }
}

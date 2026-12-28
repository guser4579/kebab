import SwiftUI

struct ThreadReplyList: View {
    let presentation: FocusedThread
    let snapshot: FeedViewModel.LocalThread
    let feedViewModel: FeedViewModel
    let rootID: UUID
    let onMoreTapped: (Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .accessibilityHidden(true)

            Text("Replies")
                .font(Style.Typography.face(14, .medium))
                .foregroundStyle(Style.Color.primaryText)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, Style.Spacing.x3)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("thread-replies-heading")

            if presentation.replies.isEmpty, snapshot.data != nil {
                Text("No replies yet")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, Style.Spacing.x2)
            }

            ForEach(presentation.replies) { reply in
                CommentRowView(
                    comment: reply,
                    feedViewModel: feedViewModel,
                    rootId: rootID,
                    snapshot: snapshot,
                    subtreeCount: snapshot.data?.subtreeCount(for: reply.id) ?? 0,
                    delivery: delivery(for: reply),
                    onMoreTapped: { onMoreTapped(reply) }
                )
            }
        }
        .padding(.top, Style.Spacing.x3)
        .padding(.bottom, Style.Spacing.x4)
    }

    private func delivery(for reply: Entry) -> ReplyDelivery? {
        guard presentation.pendingIDs.contains(reply.id) else { return nil }
        if feedViewModel.sendingReplyIDs.contains(reply.id) { return .sending }
        return .saved { feedViewModel.retryReply(reply) }
    }
}

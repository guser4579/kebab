import SwiftUI

struct ThreadReplyList: View {
    let replies: [Entry]
    let pendingIDs: Set<UUID>
    let data: ThreadData?
    let feedViewModel: FeedViewModel
    let rootID: UUID
    let onMoreTapped: (Entry) -> Void

    var body: some View {
        ForEach(replies) { reply in
            CommentRowView(
                comment: reply,
                feedViewModel: feedViewModel,
                rootId: rootID,
                subtreeCount: data?.subtreeCount(for: reply.id) ?? 0,
                delivery: delivery(for: reply),
                onMoreTapped: { onMoreTapped(reply) }
            )
        }
    }

    private func delivery(for reply: Entry) -> ReplyDelivery? {
        guard pendingIDs.contains(reply.id) else { return nil }
        if feedViewModel.sendingReplyIDs.contains(reply.id) { return .sending }
        return .saved { feedViewModel.retryReply(reply) }
    }
}

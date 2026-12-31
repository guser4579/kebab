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
    @Environment(\.activityCenterStore) private var activityCenter
    @State private var unreadDotHoldEndsAt: ContinuousClock.Instant?

    private var activityTarget: ActivityReplyTarget? { ActivityReplyTarget(reply: comment) }

    private var hasUnreadActivity: Bool {
        guard let activityTarget else { return false }
        return activityCenter?.unreadReplyIDs(for: activityTarget).isEmpty == false
    }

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

                EntryProfileRail(entry: comment, inThread: inHistory,
                                 unread: activityTarget != nil && (hasUnreadActivity || unreadDotHoldEndsAt != nil)) { insets in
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
                        EntryReactionChips(entry: comment, showsActions: showsReplyAffordance)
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
        .modifier(ActivityTargetExposure(target: ActivityReplyTarget(visible: comment)) {
            unreadDotHoldEndsAt = ContinuousClock().now.advanced(by: ReplyActivityVisibility.dotPresentationDuration)
        })
        .task(id: unreadDotHoldEndsAt) {
            guard let end = unreadDotHoldEndsAt else { return }
            do { try await ContinuousClock().sleep(until: end) } catch { return }
            guard !Task.isCancelled, unreadDotHoldEndsAt == end else { return }
            unreadDotHoldEndsAt = nil
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            EntryIdentityHeader(entry: comment, relativeTime: true, unread: hasUnreadActivity)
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

    private func detail(rootId: UUID, feedViewModel: FeedViewModel) -> some View {
        CommentDetailView(comment: comment, rootId: rootId, feedViewModel: feedViewModel, snapshot: snapshot)
            .environment(\.focusedActivityReplyID, nil)
    }
}


extension EnvironmentValues {
    @Entry var replyActivityExposureEnabled = false
}

struct ActivityTargetExposure: ViewModifier {
    let target: ActivityReplyTarget?
    var onExposure: () -> Void = {}
    @Environment(\.replyActivityExposureEnabled) private var enabled
    @Environment(\.activityCenterStore) private var activity
    @Environment(\.focusedActivityReplyID) private var focusedActivityReplyID
    @Environment(\.acknowledgeVisibleReply) private var acknowledge
    @State private var hasExposure = false

    func body(content: Content) -> some View {
        if enabled, let target, focusedActivityReplyID == nil || focusedActivityReplyID == target.entryID {
            let receipts = hasExposure ? activity?.unreadVisibleIDs(for: target) ?? [] : []
            content
                .onGeometryChange(for: Bool.self) { geometry in
                    let scroll = NamedCoordinateSpace.scrollView(axis: .vertical)
                    let row = geometry.frame(in: scroll)
                    let viewport = geometry.bounds(of: scroll)?.size ?? .zero
                    return ReplyActivityVisibility.isMeaningful(row: row, viewport: CGRect(origin: .zero, size: viewport))
                } action: { hasExposure = $0 }
                .onDisappear { hasExposure = false }
                .task(id: receipts) {
                    guard !receipts.isEmpty else { return }
                    let started = LatencyDiagnostics.clock.now
                    if activity?.unreadReplyIDs(for: target).isEmpty == false { onExposure() }
                    do { try await Task.sleep(for: ReplyActivityVisibility.acknowledgementDelay) } catch { return }
                    guard !Task.isCancelled, hasExposure else { return }
                    LatencyDiagnostics.mark(.exactExposure, since: started, count: receipts.count)
                    await acknowledge?(target)
                }
        } else {
            content
        }
    }
}

nonisolated enum ReplyActivityVisibility {
    static let acknowledgementDelay: Duration = .milliseconds(450)
    static let initialDotPresentationDuration = acknowledgementDelay * 2
    static let dotPresentationDuration = initialDotPresentationDuration * 3

    static func isMeaningful(row: CGRect, viewport: CGRect) -> Bool {
        let visible = row.intersection(viewport)
        let maximum = min(row.height, viewport.height)
        return maximum > 0 && !visible.isEmpty && visible.height >= maximum * 0.6
    }
}

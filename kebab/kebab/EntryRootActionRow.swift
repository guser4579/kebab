import SwiftUI

/// Shared display for entry controls with an optional inline count.
struct EntryActionGlyph: View {
    let icon: String
    var count: Int = 0
    var tint = Style.Color.secondary
    @ScaledMetric(relativeTo: .body) private var glyphSize = Style.Icon.glyph

    static let hitInset = (Style.Icon.actionHit - Style.Icon.grid) / 2

    var body: some View {
        HStack(spacing: Style.Spacing.base) {
            Icon(icon, glyphSize: min(glyphSize, Style.Icon.grid))
            if count > 0 {
                Text(count.formatted())
                    .font(Style.Typography.meta())
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, Self.hitInset)
        .frame(minHeight: Style.Icon.actionHit)
        .contentShape(Rectangle())
    }
}

extension View {
    func entryActionButton() -> some View {
        buttonStyle(.plain)
            .padding(.horizontal, -EntryActionGlyph.hitInset)
            .padding(.vertical, -EntryActionGlyph.hitInset)
    }

    func commentAction(count: Int, label: String) -> some View {
        entryActionButton()
            .accessibilityLabel(label)
            .accessibilityValue(count == 0 ? "" : count == 1 ? "1 comment" : "\(count.formatted()) comments")
            .accessibilityIdentifier("entry-comment-action")
    }
}

struct EntryRootActionRow: View {

    let entry: Entry
    var feedViewModel: FeedViewModel?
    let commentCount: Int
    var showResurface: Bool = true
    var showShare: Bool = true
    var onResultActivated: (() -> Void)?
    var onResurfaceTapped: (() -> Void)?
    var onCommentTapped: (() -> Void)?
    var opensFromSearch = false

    @State private var isResurfacing = false
    @Environment(\.showEntryShare) private var showEntryShare

    var body: some View {
        HStack(spacing: Style.Spacing.x4) {
            commentActionButton

            if (showResurface || entry.share_context_id != nil), !entry.isTombstone, !entry.isPending,
               let onResurfaceTapped {
                if let store = feedViewModel?.resurfaces {
                    ViewerResurfaceButton(entry: entry, store: store, action: onResurfaceTapped)
                } else {
                    ResurfaceButton(count: entry.user_id == feedViewModel?.currentUserId ? entry.resurface_count : 0) {
                        guard !isResurfacing else { return }
                        isResurfacing = true
                        onResurfaceTapped()
                    }
                }
            }

            if showShare, let showEntryShare, let feedViewModel, feedViewModel.multiplayer != nil,
               entry.user_id == feedViewModel.currentUserId,
               !entry.isPending && !entry.isTombstone && entry.parent_id == nil {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    showEntryShare(entry)
                } label: {
                    EntryActionGlyph(icon: "share-03")
                }
                .entryActionButton()
                .accessibilityLabel("Share entry")
            }

            AddEntryReactionButton(entry: entry)
        }
        .frame(minHeight: 24, alignment: .leading)
        .onChange(of: entry.resurface_count) {
            isResurfacing = false
        }
    }

    @ViewBuilder
    private var commentActionButton: some View {
        if let onCommentTapped {
            Button(action: onCommentTapped) {
                EntryActionGlyph(icon: "message-circle", count: commentCount)
            }
            .commentAction(count: commentCount, label: "Add comment")
            .disabled(entry.isTombstone)
        } else if let feedViewModel {
            NavigationLink(destination: EntryRootDestination(
                entry: entry, feedViewModel: feedViewModel, opensFromSearch: opensFromSearch
            )) {
                EntryActionGlyph(icon: "message-circle", count: commentCount)
            }
            .commentAction(count: commentCount, label: "Open entry")
            .simultaneousGesture(TapGesture().onEnded { onResultActivated?() })
        } else {
            Button {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            } label: {
                EntryActionGlyph(icon: "message-circle", count: commentCount)
            }
            .commentAction(count: commentCount, label: "Open entry")
        }
    }
}

struct EntryRootDestination: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    let opensFromSearch: Bool
    var onRemoveFromCollection: (() async -> Void)?

    var body: some View {
        if opensFromSearch {
            SearchEntryDestination(entry: entry, rootID: entry.id, feedViewModel: feedViewModel)
        } else {
            EntryDetailView(entry: entry, feedViewModel: feedViewModel, onRemoveFromCollection: onRemoveFromCollection)
        }
    }
}

private struct ViewerResurfaceButton: View {
    let entry: Entry
    @ObservedObject var store: ResurfaceStore
    let action: () -> Void

    var body: some View {
        ResurfaceButton(count: store.count(for: entry), action: action)
    }
}

private struct ResurfaceButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            action()
        } label: {
            EntryActionGlyph(icon: "refresh-04", count: count,
                             tint: count > 0 ? Style.Color.resurface : Style.Color.secondary)
        }
        .entryActionButton()
        .accessibilityLabel("Resurface entry")
        .accessibilityValue(count.formatted())
    }
}

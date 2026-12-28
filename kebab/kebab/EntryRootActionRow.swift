import SwiftUI

/// Root-entry actions with an optional chat shortcut to `EntryDetailView`.
/// Used by feed rows (`includeChat: true`) and root `EntryDetailView` (`includeChat: false`).
struct EntryRootActionRow: View {

    let entry: Entry
    var feedViewModel: FeedViewModel?
    var includeChat: Bool
    var showResurface: Bool = true
    var onResultActivated: (() -> Void)?
    var onResurfaceTapped: (() -> Void)?

    @State private var isResurfacing = false
    @Environment(\.showEntryShare) private var showEntryShare

    var body: some View {
        HStack(spacing: Style.Spacing.x4) {
            if includeChat {
                Group {
                    if let feedViewModel = feedViewModel {
                        NavigationLink(destination: EntryDetailView(entry: entry, feedViewModel: feedViewModel)) {
                            Icon("message-circle")
                                .foregroundColor(Style.Color.secondary)
                                .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                        .simultaneousGesture(TapGesture().onEnded { onResultActivated?() })
                    } else {
                        Button {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        } label: {
                            Icon("message-circle")
                                .foregroundColor(Style.Color.secondary)
                                .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                    }
                }
                .accessibilityLabel("Open entry")
            }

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

            if let showEntryShare, let feedViewModel, feedViewModel.multiplayer != nil,
               entry.user_id == feedViewModel.currentUserId,
               !entry.isPending && !entry.isTombstone && entry.parent_id == nil {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    showEntryShare(entry)
                } label: {
                    Icon("share-03")
                        .foregroundColor(Style.Color.secondary)
                        .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                .accessibilityLabel("Share entry")
            }
        }
        .frame(minHeight: 24, alignment: .leading)
        .onChange(of: entry.resurface_count) {
            isResurfacing = false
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
            HStack(spacing: Style.Spacing.base) {
                Icon("refresh-04")
                if count > 0 {
                    Text(count.formatted())
                        .font(Style.Typography.meta())
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .foregroundColor(count > 0 ? Style.Color.resurface : Style.Color.secondary)
            .padding(.horizontal, (Style.Icon.actionHit - Style.Icon.grid) / 2)
            .frame(height: Style.Icon.actionHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -(Style.Icon.actionHit - Style.Icon.grid) / 2)
        .padding(.vertical, -(Style.Icon.actionHit - Style.Icon.grid) / 2)
        .accessibilityLabel("Resurface entry")
        .accessibilityValue(count.formatted())
    }
}

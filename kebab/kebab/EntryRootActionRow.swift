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
    @State private var sharing = false

    var body: some View {
        HStack(spacing: Style.Spacing.x4) {
            if includeChat {
                Group {
                    if let feedViewModel = feedViewModel {
                        NavigationLink(destination: EntryDetailView(entry: entry, feedViewModel: feedViewModel)) {
                            Icon("message-circle")
                                .foregroundColor(Style.Color.secondary)
                        }
                        .simultaneousGesture(TapGesture().onEnded { onResultActivated?() })
                    } else {
                        Button {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        } label: {
                            Icon("message-circle")
                                .foregroundColor(Style.Color.secondary)
                        }
                    }
                }
                .accessibilityLabel("Open entry")
            }

            if showResurface && !entry.isTombstone &&
                (entry.share_context_id == nil || entry.user_id == feedViewModel?.currentUserId) {
                Button {
                    guard !isResurfacing else { return }
                    isResurfacing = true
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    onResurfaceTapped?()
                } label: {
                    Icon("refresh-04")
                        .foregroundColor(Style.Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                .accessibilityLabel("Resurface entry")
                .accessibilityValue(String(entry.resurface_count))
            }

            if let feedViewModel, feedViewModel.multiplayer != nil,
               entry.user_id == feedViewModel.currentUserId,
               !entry.isPending && !entry.isTombstone && entry.parent_id == nil {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    sharing = true
                } label: {
                    Icon("share-03")
                        .foregroundColor(Style.Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                .accessibilityLabel("Share entry")
                .sheet(isPresented: $sharing) {
                    MultiplayerShareView(entry: entry, feedViewModel: feedViewModel)
                        .presentationDetents([.medium])
                }
            }
        }
        .frame(minHeight: 24, alignment: .leading)
        .onChange(of: entry.resurface_count) {
            isResurfacing = false
        }
    }
}

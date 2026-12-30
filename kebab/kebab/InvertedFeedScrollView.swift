import SwiftUI

/// The primary feed's scroll container.
///
/// Renders `items` (newest first) upright, so the newest item sits at the
/// top and the view opens there with zero programmatic scrolling: offset 0
/// IS the live edge. Older history loads are plain appends past the far
/// end — geometrically exact, no anchoring APIs.
///
/// Everything exposed to callers is in product terms:
///   - `onLiveEdgeChange`: the newest item is / is no longer on screen
///   - `distanceFromLiveEdge`: points of content between the viewport and
///     the newest item (exact — the origin side is always materialized)
///   - `onApproachHistoryEnd`: the user is nearing the oldest loaded item;
///     fire the next page prefetch
///   - `scrollToLiveEdgeSignal`: bump to return to the newest item
struct InvertedFeedScrollView<Item: Identifiable, Row: View>: View where Item.ID == UUID {

    let items: [Item]                       // newest first
    /// Points from the live edge within which the feed still counts as live.
    ///
    /// Deliberately tight. The tolerance exists to absorb settling and
    /// rounding at rest, not to forgive real scrolling: anything wider lets
    /// an arrival insert at index 0 while the viewport stays put, landing
    /// the new row just above the visible area with no FAB to announce it —
    /// the store believes the user is watching the live edge, so it never
    /// buffers. Below this threshold the user is at the top and arrivals
    /// flow in; above it they are browsing history and arrivals wait.
    var liveEdgeTolerance: CGFloat = 12
    /// Screens of remaining history below which the next page is prefetched.
    var prefetchScreens: CGFloat = 2.5
    @Binding var scrollToLiveEdgeSignal: Int
    var bottomClearance: CGFloat
    @Environment(\.displayScale) private var displayScale
    var onLiveEdgeChange: ((Bool) -> Void)? = nil
    var historyDistance: CGFloat
    var onScrollActivity: ((Bool) -> Void)? = nil
    var onBeyondOneScreen: ((Bool) -> Void)? = nil
    var onApproachHistoryEnd: (() -> Void)? = nil
    var onVisibleAnchorChange: ((UUID?) -> Void)? = nil
    @ViewBuilder let row: (Item) -> Row

    @State private var isAtLiveEdge = true
    private enum FeedAnchor: Hashable { case newest }
    @State private var isNearHistory = false
    @State private var lastPrefetchedItemCount: Int?

    private struct Thresholds: Equatable {
        var live: Bool
        var beyondScreen: Bool
        var nearHistory: Bool
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // A constant target outside the lazy stack is already
                    // measured on the first jump, regardless of row heights.
                    Color.clear.frame(height: 1 / displayScale).id(FeedAnchor.newest)
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            row(item)
                        }
                    }
                    .scrollTargetLayout()
                }
                // Keep the last row reachable above the floating controls.
                // This space scrolls with the rows, inside the full viewport.
                .padding(.bottom, bottomClearance)
            }
            .accessibilityIdentifier("feed-viewport")
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Thresholds.self) { geometry in
                let distance = max(0, geometry.contentOffset.y + geometry.contentInsets.top)
                let remaining = geometry.contentSize.height - (geometry.contentOffset.y + geometry.containerSize.height)
                let nearHistory = remaining < geometry.containerSize.height * prefetchScreens
                return Thresholds(live: distance <= liveEdgeTolerance, beyondScreen: distance > historyDistance,
                                  nearHistory: nearHistory)
            } action: { old, new in
                if old.live != new.live {
                    isAtLiveEdge = new.live
                    onLiveEdgeChange?(new.live)
                }
                if old.beyondScreen != new.beyondScreen { onBeyondOneScreen?(new.beyondScreen) }
                if isNearHistory != new.nearHistory { isNearHistory = new.nearHistory }
                requestHistoryIfNeeded()
            }
            .onChange(of: items.count) { _, _ in
                requestHistoryIfNeeded()
            }
            .onScrollPhaseChange { _, phase in
                onScrollActivity?(phase != .idle)
            }
            .onScrollTargetVisibilityChange(idType: UUID.self, threshold: 0.01) { ids in
                let visible = Set(ids)
                onVisibleAnchorChange?(items.first { visible.contains($0.id) }?.id)
            }
            .onDisappear { onScrollActivity?(false) }
            .onChange(of: scrollToLiveEdgeSignal) { _, _ in
                if isAtLiveEdge { onLiveEdgeChange?(true) }
                // Resolve the permanent edge in one layout. Animating this
                // transaction also animates a lazy stack's new height estimates.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(FeedAnchor.newest, anchor: .top)
                }
            }
        }
    }

    private func requestHistoryIfNeeded() {
        // A lazy stack can change its estimated height on each layout pass.
        // Prefetch when the viewport approaches history or another page
        // appears, without writing back every transient height estimate.
        guard isNearHistory, lastPrefetchedItemCount != items.count else { return }
        lastPrefetchedItemCount = items.count
        onApproachHistoryEnd?()
    }

}

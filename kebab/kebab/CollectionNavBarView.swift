//
//  CollectionNavBarView.swift
//  kebab
//

import SwiftUI

/// Primary feed navigation between the sticky header and the feed:
/// `All → Parent collection → optional Sub-collection refinement`.
///
/// The active parent tab also carries the selected child's name and opens
/// the contextual selector. Collection management remains a separate action.
struct CollectionNavBarView: View {
    let parentCollections: [Collection]
    let subCollections: (UUID) -> [Collection]
    let activeFilter: CollectionFilter?
    let parentIdForCollection: (UUID) -> UUID?
    let onSelectAll: () -> Void
    let onSelectParent: (Collection) -> Void
    let onShowSubcollections: (Collection, [Collection]) -> Void
    let onPlusTapped: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var textZoneHeight: CGFloat = 24

    private var rowHeight: CGFloat { max(44, textZoneHeight + 8) }
    private let plusWidth: CGFloat = 56

    /// The parent tab that should render as selected: the filtered parent
    /// itself, or the parent of the filtered sub-collection.
    private var selectedParentId: UUID? {
        switch activeFilter {
        case .all(let parentId):
            return parentId
        case .single(let id):
            return parentIdForCollection(id)
        case nil:
            return nil
        }
    }

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                let navigationWidth = max(0, geometry.size.width - plusWidth)
                // Give large accessibility text more of the viewport so the
                // parent contributes recognizable context even on narrow phones.
                let breadcrumbWidth = navigationWidth * (typeSize.isAccessibilitySize ? 0.8 : 0.6)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Style.Spacing.x4 + Style.Spacing.x2) {
                            parentTab(label: "All", isSelected: selectedParentId == nil, action: onSelectAll) {
                                tabName("All", isSelected: selectedParentId == nil)
                            }
                            .id("all")

                            ForEach(parentCollections) { parent in
                                let isSelected = selectedParentId == parent.id
                                let children = isSelected ? subCollections(parent.id) : []
                                let child = children.first { activeFilter == .single(id: $0.id) }
                                parentTab(
                                    label: child.map { "\(parent.name), \($0.name)" } ?? parent.name,
                                    isSelected: isSelected,
                                    opensSelector: !children.isEmpty,
                                    action: {
                                        if children.isEmpty { onSelectParent(parent) }
                                        else { onShowSubcollections(parent, children) }
                                    }
                                ) {
                                    if children.isEmpty {
                                        tabName(parent.name.collectionCompactDisplayName, isSelected: isSelected)
                                    } else {
                                        breadcrumb(parent: parent, child: child, maxWidth: breadcrumbWidth)
                                    }
                                }
                                .id(parent.id)
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { _ in
                                    // Only a size change can reposition an already-selected tab.
                                    // The user remains free to scroll it offscreen.
                                    if isSelected { keepVisible(parent.id, with: proxy) }
                                }
                            }
                        }
                        .padding(.leading, Style.Spacing.x4)
                        .padding(.trailing, Style.Spacing.x2)
                    }
                    .frame(width: navigationWidth)
                    .accessibilityIdentifier("collection-navigation")
                    .onChange(of: selectedParentId) { _, id in
                        keepVisible(id.map(AnyHashable.init) ?? AnyHashable("all"), with: proxy)
                    }
                }

                // Keep the stationary management control outside the scrolling
                // viewport so the scroll position accounts for its actual edge.
                plusButton
                    .padding(.trailing, Style.Spacing.x4)
                    .offset(y: -4)
                    .frame(width: plusWidth, height: rowHeight, alignment: .trailing)
            }
        }
        .frame(height: rowHeight)
        .background(Style.Color.background)
    }

    private func keepVisible(_ id: AnyHashable, with proxy: ScrollViewProxy) {
        // The default anchor scrolls only as far as needed to reveal the tab.
        withAnimation(reduceMotion ? nil : Style.Animation.composerState) {
            proxy.scrollTo(id)
        }
    }

    private func parentTab<Label: View>(
        label: String,
        isSelected: Bool,
        opensSelector: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Label
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                content()
                Spacer(minLength: 0)

                RoundedRectangle(cornerRadius: 1)
                    .fill(isSelected ? Style.Color.primaryText : SwiftUI.Color.clear)
                    .frame(height: 2)
                    .padding(.bottom, 6)
            }
            .frame(height: rowHeight)
            .frame(minWidth: Style.Icon.actionHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(opensSelector ? "Choose a subcollection" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func tabName(_ name: String, isSelected: Bool) -> some View {
        Text(name)
            .font(isSelected ? Style.Typography.face(16, .medium) : Style.Typography.body())
            .foregroundStyle(isSelected ? Style.Color.primaryText : Style.Color.secondary)
            .lineLimit(1)
    }

    private func breadcrumb(parent: Collection, child: Collection?, maxWidth: CGFloat) -> some View {
        CollectionBreadcrumbLayout(maxWidth: maxWidth, parentShare: typeSize.isAccessibilitySize ? 0.42 : 0.38) {
            tabName(parent.name, isSelected: child == nil)
            if let child {
                tabName("/", isSelected: false)
                tabName(child.name, isSelected: true)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Style.Color.secondary)
        }
    }

    private var plusButton: some View {
        Button(action: { onPlusTapped() }) {
            // All → +; any collection/sub-collection context → gear. Cosmetic
            // only: the same contextual action sits behind both glyphs.
            Group {
                if activeFilter == nil {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        // Same 24pt glyph frame as the header icons so the +
                        // centers under the search control.
                        .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                } else {
                    Icon("settings", glyphSize: 20)
                }
            }
            .foregroundColor(Style.Color.primaryText)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(activeFilter == nil ? "New collection" : "Collection actions")
        // The container animates on scope change; the glyph swap must not —
        // it lands instantly.
        .transaction { $0.animation = nil }
        // Enlarge hit area without affecting layout (EntryRowView pattern).
        .padding(10)
        .contentShape(Rectangle())
        .padding(-10)
    }

}

/// Keeps unshortened names when they fit. On overflow, preserve a portion
/// of the parent for context and give the active child the remaining space.
private struct CollectionBreadcrumbLayout: Layout {
    let maxWidth: CGFloat
    let parentShare: CGFloat
    private let spacing = Style.Spacing.base

    private func widths(for subviews: Subviews) -> [CGFloat] {
        var widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        let gaps = spacing * CGFloat(subviews.count - 1)
        if widths.count == 4 {
            let nameBudget = max(0, maxWidth - widths[1] - widths[3] - gaps)
            if widths[0] + widths[2] > nameBudget {
                widths[0] = min(widths[0], max(nameBudget * parentShare, nameBudget - widths[2]))
                widths[2] = min(widths[2], nameBudget - widths[0])
            }
        } else {
            widths[0] = min(widths[0], max(0, maxWidth - widths[1] - gaps))
        }
        return widths
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = widths(for: subviews)
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: widths.reduce(0, +) + spacing * CGFloat(subviews.count - 1), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = widths(for: subviews)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

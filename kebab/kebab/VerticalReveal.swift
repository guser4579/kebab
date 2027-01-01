import SwiftUI

/// The caller owns the user-action transaction. Interpolating the view keeps
/// content mounted only while it has a visible height, including on reversal.
struct VerticalReveal<Content: View, Preview: View>: View, Animatable {
    let isExpanded: Bool
    private let collapsedHeight: CGFloat
    private let preview: () -> Preview
    private let content: () -> Content
    private var progress: CGFloat

    init(isExpanded: Bool, collapsedHeight: CGFloat, @ViewBuilder preview: @escaping () -> Preview,
         @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.collapsedHeight = collapsedHeight
        self.preview = preview
        self.content = content
        progress = isExpanded ? 1 : 0
    }

    init(isExpanded: Bool, @ViewBuilder content: @escaping () -> Content) where Preview == EmptyView {
        self.init(isExpanded: isExpanded, collapsedHeight: 0, preview: { EmptyView() }, content: content)
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        RevealLayout(visibleFraction: min(max(progress, 0), 1), collapsedHeight: collapsedHeight) {
            if progress > 0 {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transaction { $0.animation = nil }
                    .transition(.identity)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(!isExpanded || progress < 1)
            } else {
                preview()
                    .transaction { $0.animation = nil }
                    .transition(.identity)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .allowsHitTesting(progress == 0 || isExpanded)
    }
}

private struct RevealLayout: Layout {
    let visibleFraction: CGFloat
    let collapsedHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let natural = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        if visibleFraction == 0 { return natural }
        let minimum = min(collapsedHeight, natural.height)
        return CGSize(width: natural.width, height: minimum + (natural.height - minimum) * visibleFraction)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, anchor: .topLeading,
                      proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

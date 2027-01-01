import SwiftUI

/// The caller owns the user-action transaction. Interpolating the view keeps
/// content mounted only while it has a visible height, including on reversal.
struct VerticalReveal<Content: View>: View, Animatable {
    let isExpanded: Bool
    @ViewBuilder let content: () -> Content
    private var progress: CGFloat

    init(isExpanded: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.content = content
        progress = isExpanded ? 1 : 0
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        RevealLayout(visibleFraction: min(max(progress, 0), 1)) {
            if progress > 0 {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transaction { $0.animation = nil }
                    .transition(.identity)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(!isExpanded)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .allowsHitTesting(isExpanded)
    }
}

private struct RevealLayout: Layout {
    let visibleFraction: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else {
            return CGSize(width: proposal.width ?? 0, height: 0)
        }
        let natural = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: natural.width, height: natural.height * visibleFraction)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, anchor: .topLeading,
                      proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

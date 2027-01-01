import SwiftUI

/// A disclosure slot whose children always lay out at their final width.
/// The parent consumes only the visible height, so neighboring rows move
/// with the edge of the slot. The caller owns the user-action transaction.
struct VerticalReveal<Content: View>: View {
    let isExpanded: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        RevealLayout(progress: isExpanded ? 1 : 0) {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .transaction { $0.animation = nil }
        }
        .clipped()
        .allowsHitTesting(isExpanded)
        .accessibilityElement(children: .contain)
        .accessibilityHidden(!isExpanded)
    }
}

private struct RevealLayout: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private var visibleFraction: CGFloat { min(max(progress, 0), 1) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        if visibleFraction == 0, let width = proposal.width, width.isFinite {
            return CGSize(width: width, height: 0)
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

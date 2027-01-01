import SwiftUI

/// A stable-width disclosure with a clipped, animated height. The expanded
/// content remains mounted through concealment and is released at completion.
struct VerticalReveal<Content: View, Preview: View>: View {
    let isExpanded: Bool
    private let collapsedHeight: CGFloat
    private let animationTrigger: Bool?
    private let preview: () -> Preview
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsExpandedHeight: Bool
    @State private var rendersExpandedContent: Bool
    @State private var transitionRevision = 0

    init(isExpanded: Bool, collapsedHeight: CGFloat, animationTrigger: Bool? = nil,
         @ViewBuilder preview: @escaping () -> Preview,
         @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.collapsedHeight = collapsedHeight
        self.animationTrigger = animationTrigger
        self.preview = preview
        self.content = content
        _showsExpandedHeight = State(initialValue: isExpanded)
        _rendersExpandedContent = State(initialValue: isExpanded)
    }

    init(isExpanded: Bool, animationTrigger: Bool? = nil,
         @ViewBuilder content: @escaping () -> Content) where Preview == EmptyView {
        self.init(isExpanded: isExpanded, collapsedHeight: 0, animationTrigger: animationTrigger,
                  preview: { EmptyView() }, content: content)
    }

    var body: some View {
        RevealLayout(progress: showsExpandedHeight ? 1 : 0, collapsedHeight: collapsedHeight,
                     rendersExpandedContent: rendersExpandedContent) {
            if rendersExpandedContent {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transaction { $0.animation = nil }
                    .transition(.identity)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(!isExpanded)
            } else {
                preview()
                    .transaction { $0.animation = nil }
                    .transition(.identity)
            }
        }
        .clipped()
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .allowsHitTesting(isExpanded || !rendersExpandedContent)
        .onChange(of: Target(expanded: isExpanded, trigger: animationTrigger)) { before, target in
            guard before.expanded != target.expanded else { return }
            update(expanded: target.expanded, animate: target.trigger == nil || before.trigger != target.trigger)
        }
    }

    private struct Target: Equatable {
        let expanded: Bool
        let trigger: Bool?
    }

    private func update(expanded: Bool, animate: Bool) {
        transitionRevision += 1
        let revision = transitionRevision
        let instant = reduceMotion || !animate
        var transaction = Style.Animation.verticalReveal(reduceMotion: instant)
        if !expanded && !instant {
            transaction.addAnimationCompletion(criteria: .logicallyComplete) {
                guard revision == transitionRevision else { return }
                rendersExpandedContent = false
            }
        }
        withTransaction(transaction) {
            if expanded || instant { rendersExpandedContent = expanded }
            showsExpandedHeight = expanded
        }
    }
}

private struct RevealLayout: Layout {
    var progress: CGFloat
    let collapsedHeight: CGFloat
    let rendersExpandedContent: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        guard let content = subviews.first else {
            return CGSize(width: proposedWidth ?? 0, height: 0)
        }
        let natural = content.sizeThatFits(ProposedViewSize(width: proposedWidth, height: nil))
        let width = proposedWidth ?? natural.width
        guard rendersExpandedContent else { return CGSize(width: width, height: natural.height) }
        let fraction = min(max(progress, 0), 1)
        let minimum = min(collapsedHeight, natural.height)
        return CGSize(width: width, height: minimum + (natural.height - minimum) * fraction)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, anchor: .topLeading,
                      proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

import SwiftUI

/// An inline disclosure with a fixed content width and an interpolated
/// visible height. A frame clock runs only while the edge is moving.
struct VerticalReveal<Content: View, Preview: View>: View {
    let isExpanded: Bool
    private let collapsedHeight: CGFloat
    private let animationTrigger: Bool?
    private let preview: () -> Preview
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled: CGFloat
    @State private var motion: Motion?

    init(isExpanded: Bool, collapsedHeight: CGFloat, animationTrigger: Bool? = nil,
         @ViewBuilder preview: @escaping () -> Preview,
         @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.collapsedHeight = collapsedHeight
        self.animationTrigger = animationTrigger
        self.preview = preview
        self.content = content
        _settled = State(initialValue: isExpanded ? 1 : 0)
    }

    init(isExpanded: Bool, animationTrigger: Bool? = nil,
         @ViewBuilder content: @escaping () -> Content) where Preview == EmptyView {
        self.init(isExpanded: isExpanded, collapsedHeight: 0, animationTrigger: animationTrigger,
                  preview: { EmptyView() }, content: content)
    }

    var body: some View {
        TimelineView(.animation(paused: motion == nil)) { context in
            let complete = motion?.isComplete(at: context.date) ?? false
            let progress = motion?.value(at: context.date) ?? settled
            RevealLayout(progress: progress, collapsedHeight: collapsedHeight) {
                if progress > 0 {
                    content()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .contain)
                        .accessibilityHidden(!isExpanded || progress < 1)
                } else {
                    preview()
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .allowsHitTesting(progress == 0 || isExpanded)
            .onChange(of: complete) { _, finished in
                if finished { settle(at: context.date) }
            }
        }
        .transaction {
            $0.animation = nil
            $0.scrollContentOffsetAdjustmentBehavior = .disabled
        }
        .onChange(of: Target(expanded: isExpanded, trigger: animationTrigger)) { before, target in
            guard before.expanded != target.expanded else { return }
            update(expanded: target.expanded, animate: target.trigger == nil || before.trigger != target.trigger)
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { update(expanded: isExpanded, animate: false) }
        }
    }

    private struct Target: Equatable {
        let expanded: Bool
        let trigger: Bool?
    }

    private struct Motion {
        let start: Date
        let origin: CGFloat
        let destination: CGFloat

        func value(at date: Date) -> CGFloat {
            let elapsed = date.timeIntervalSince(start) / Style.Animation.verticalRevealDuration
            if elapsed >= 1 { return destination }
            let fraction = Style.Animation.verticalRevealProgress(elapsed)
            return origin + (destination - origin) * fraction
        }

        func isComplete(at date: Date) -> Bool {
            date.timeIntervalSince(start) >= Style.Animation.verticalRevealDuration
        }
    }

    private func update(expanded: Bool, animate: Bool) {
        let destination: CGFloat = expanded ? 1 : 0
        let now = Date.now
        let position = motion?.value(at: now) ?? settled
        guard animate, !reduceMotion, position != destination else {
            settled = destination
            motion = nil
            return
        }
        motion = Motion(start: now, origin: position, destination: destination)
    }

    private func settle(at date: Date) {
        guard let motion, motion.isComplete(at: date) else { return }
        settled = motion.destination
        self.motion = nil
    }
}

private struct RevealLayout: Layout {
    let progress: CGFloat
    let collapsedHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let natural = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        guard progress > 0 else { return natural }
        let minimum = min(collapsedHeight, natural.height)
        return CGSize(width: natural.width, height: minimum + (natural.height - minimum) * progress)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, anchor: .topLeading,
                      proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

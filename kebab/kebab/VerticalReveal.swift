import SwiftUI
import Combine
import QuartzCore

/// An inline disclosure with a fixed content width and an interpolated
/// visible height. A frame clock runs only while the edge is moving.
struct VerticalReveal<Content: View, Preview: View>: View {
    let isExpanded: Bool
    private let collapsedHeight: CGFloat
    private let animationTrigger: Bool?
    private let preview: () -> Preview
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var motion: RevealMotion

    init(isExpanded: Bool, collapsedHeight: CGFloat, animationTrigger: Bool? = nil,
         @ViewBuilder preview: @escaping () -> Preview,
         @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.collapsedHeight = collapsedHeight
        self.animationTrigger = animationTrigger
        self.preview = preview
        self.content = content
        _motion = StateObject(wrappedValue: RevealMotion(progress: isExpanded ? 1 : 0))
    }

    init(isExpanded: Bool, animationTrigger: Bool? = nil,
         @ViewBuilder content: @escaping () -> Content) where Preview == EmptyView {
        self.init(isExpanded: isExpanded, collapsedHeight: 0, animationTrigger: animationTrigger,
                  preview: { EmptyView() }, content: content)
    }

    var body: some View {
        let progress = motion.progress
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
        .transaction {
            $0.animation = nil
            $0.scrollContentOffsetAdjustmentBehavior = .disabled
        }
        .onChange(of: Target(expanded: isExpanded, trigger: animationTrigger)) { before, target in
            guard before.expanded != target.expanded else { return }
            let animate = target.trigger == nil || before.trigger != target.trigger
            motion.move(to: target.expanded ? 1 : 0, animated: animate && !reduceMotion)
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { motion.move(to: isExpanded ? 1 : 0, animated: false) }
        }
        .onDisappear { motion.move(to: isExpanded ? 1 : 0, animated: false) }
    }

    private struct Target: Equatable {
        let expanded: Bool
        let trigger: Bool?
    }
}

/// Layout alone owns the measured size. The link only supplies a progress
/// value and is invalidated at the endpoint or when the view disappears.
@MainActor
private final class RevealMotion: NSObject, ObservableObject {
    @Published private(set) var progress: CGFloat
    private var displayLink: CADisplayLink?
    private var startedAt: CFTimeInterval = 0
    private var origin: CGFloat = 0
    private var destination: CGFloat = 0

    init(progress: CGFloat) {
        self.progress = progress
        super.init()
    }

    func move(to destination: CGFloat, animated: Bool) {
        displayLink?.invalidate()
        displayLink = nil
        guard animated, progress != destination else {
            setProgress(destination)
            return
        }
        origin = progress
        self.destination = destination
        startedAt = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        let elapsed = (link.timestamp - startedAt) / Style.Animation.verticalRevealDuration
        if elapsed >= 1 {
            setProgress(destination)
            link.invalidate()
            displayLink = nil
        } else {
            let fraction = Style.Animation.verticalRevealProgress(elapsed)
            setProgress(origin + (destination - origin) * fraction)
        }
    }

    private func setProgress(_ value: CGFloat) {
        guard progress != value else { return }
        var transaction = Transaction(animation: nil)
        transaction.scrollContentOffsetAdjustmentBehavior = .disabled
        withTransaction(transaction) { progress = value }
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

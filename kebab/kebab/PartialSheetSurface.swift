import SwiftUI
import UIKit

enum BottomEdgeSurface {
    static var gutter: CGFloat { Style.Layout.partialSheetGutter }

    static var fixedContainerShape: ConcentricRectangle {
        let corner = Edge.Corner.Style.fixed(Style.Layout.bottomContainerCornerRadius)
        return ConcentricRectangle(topLeadingCorner: corner, topTrailingCorner: corner,
                                   bottomLeadingCorner: .concentric(minimum: corner),
                                   bottomTrailingCorner: .concentric(minimum: corner))
    }
}

enum PartialSheetMotion {
    static let transition: Animation = .easeInOut(duration: 0.25)
    static let returnToRest: Animation = .spring(duration: 0.3, bounce: 0.12)
}

/// Owns the only contextual sheet slot for the signed-in app. It keeps the
/// outgoing sheet mounted until its transition ends. An interruption replaces
/// the pending request and supersedes the outgoing sheet's deferred action.
@Observable
final class PartialSheetPresenter {
    private struct Request {
        let id: UUID
        let onDismiss: () -> Void
        let content: (PartialSheetActions) -> AnyView
    }

    private var current: Request?
    private var pending: Request?
    private(set) var isVisible = false
    var reduceMotion = false

    var isPresented: Bool { current != nil }
    var currentID: UUID? { current?.id }

    func isDisplaying(_ id: UUID) -> Bool {
        current?.id == id && isVisible
    }

    func present<Sheet: View>(
        id: UUID = UUID(),
        onDismiss: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (PartialSheetActions) -> Sheet
    ) {
        if isDisplaying(id) || pending?.id == id { return }
        let request = Request(id: id, onDismiss: onDismiss, content: { AnyView(content($0)) })
        if let current {
            pending = request
            dismiss(current.id)
        } else {
            show(request)
        }
    }

    func dismissCurrent() {
        if let currentID { dismiss(currentID) }
    }

    func dismiss(_ id: UUID, after completion: (() -> Void)? = nil) {
        guard let current, current.id == id, isVisible else { return }
        resignKeyboard()
        withAnimation(reduceMotion ? nil : PartialSheetMotion.transition, completionCriteria: .removed) {
            isVisible = false
        } completion: { [weak self] in
            guard let self, self.current?.id == id else { return }
            self.current = nil
            if self.pending?.id != id { current.onDismiss() }
            if let pending = self.pending {
                self.pending = nil
                self.show(pending)
            } else {
                completion?()
            }
        }
    }

    @ViewBuilder
    func content() -> some View {
        if let current {
            current.content(PartialSheetActions { [weak self] completion in
                self?.dismiss(current.id, after: completion)
            })
            .id(current.id)
        }
    }

    private func show(_ request: Request) {
        resignKeyboard()
        withAnimation(reduceMotion ? nil : PartialSheetMotion.transition) {
            current = request
            isVisible = true
        }
    }

    private func resignKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }
}

struct PartialSheetActions {
    fileprivate let close: ((() -> Void)?) -> Void

    func dismiss(after completion: (() -> Void)? = nil) {
        close(completion)
    }
}

private struct PartialSheetHost: ViewModifier {
    let presenter: PartialSheetPresenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cornerRadius = Style.Layout.partialSheetMinimumCornerRadius

    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            // Only the foreground sheet follows its keyboard. Otherwise the
            // composer behind it rises too and leaves a second curved edge.
            content
                .ignoresSafeArea(presenter.isPresented ? .keyboard : [], edges: .bottom)
                .accessibilityHidden(presenter.isPresented)
                .allowsHitTesting(!presenter.isPresented)

            ZStack(alignment: .bottom) {
                if presenter.isVisible {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .onTapGesture { presenter.dismissCurrent() }
                        .accessibilityHidden(true)
                        .transition(reduceMotion ? .identity : .opacity)
                    presenter.content()
                        .environment(\.partialSheetCornerRadius, cornerRadius)
                        .accessibilityAction(.escape) { presenter.dismissCurrent() }
                        .transition(reduceMotion ? .identity : .move(edge: .bottom))
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(presenter.isVisible)
        }
        .background {
            SheetCornerRadiusProbe { cornerRadius = $0 }
                .padding(BottomEdgeSurface.gutter)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .environment(\.partialSheets, presenter)
        .onChange(of: reduceMotion, initial: true) { _, enabled in
            presenter.reduceMotion = enabled
        }
    }
}

/// Measures the resting bottom corners at the physical display edge. The
/// probe stays there while the keyboard or a drag moves the visible sheet.
private struct SheetCornerRadiusProbe: UIViewRepresentable {
    let onResolve: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        let radius = UICornerRadius.containerConcentric(minimum: Style.Layout.partialSheetMinimumCornerRadius)
        view.cornerConfiguration = .uniformCorners(radius: radius)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.onResolve = onResolve
    }

    final class Probe: UIView {
        var onResolve: ((CGFloat) -> Void)?
        private var resolvedRadius: CGFloat?

        override func layoutSubviews() {
            super.layoutSubviews()
            guard window != nil, !bounds.isEmpty else { return }
            let radius = effectiveRadius(corner: [.bottomLeft, .bottomRight])
            guard radius != resolvedRadius else { return }
            resolvedRadius = radius
            DispatchQueue.main.async { [weak self] in
                guard let self, self.resolvedRadius == radius else { return }
                self.onResolve?(radius)
            }
        }
    }
}

private struct PartialSheetChrome: ViewModifier {
    let onDismiss: () -> Void
    @Environment(\.partialSheetCornerRadius) private var cornerRadius
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        let contour = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        PixelAlignedSheetLayout(scale: displayScale) { content }
            .background { Style.Color.background }
            .overlay {
                contour.stroke(Style.Color.separator, lineWidth: 2)
                    .allowsHitTesting(false)
            }
            // The opaque fill and stroke meet at one clip. The outer half
            // of the centered stroke is cut away, leaving one point inside.
            .clipShape(contour)
            .draggableSheet(onDismiss: onDismiss)
            .padding(.horizontal, BottomEdgeSurface.gutter)
            .padding(.bottom, BottomEdgeSurface.gutter)
    }
}

private struct PixelAlignedSheetLayout: Layout {
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = subviews[0].sizeThatFits(proposal)
        // With the bottom edge anchored, whole-pixel height also aligns the
        // opposite edge when scaled text has fractional line heights.
        size.height = (size.height * scale).rounded(.up) / scale
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}

extension EnvironmentValues {
    @Entry var partialSheets: PartialSheetPresenter?
    @Entry fileprivate var partialSheetCornerRadius = Style.Layout.partialSheetMinimumCornerRadius
}

extension View {
    func partialSheetHost(_ presenter: PartialSheetPresenter) -> some View {
        modifier(PartialSheetHost(presenter: presenter))
    }

    func partialSheetSurface(onDismiss: @escaping () -> Void) -> some View {
        modifier(PartialSheetChrome(onDismiss: onDismiss))
    }

    func bottomEdgeSurface(
        shape: ConcentricRectangle,
        fill: SwiftUI.Color
    ) -> some View {
        background { shape.fill(fill) }
            .mask { shape.fill(SwiftUI.Color.black) }
    }
}

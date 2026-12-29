import SwiftUI
import UIKit

enum BottomEdgeSurface {
    static var gutter: CGFloat { Style.Layout.partialSheetGutter }

    static var sheetShape: ConcentricRectangle {
        let corner = Edge.Corner.Style.fixed(Style.Layout.partialSheetCornerRadius)
        return ConcentricRectangle(uniformTopCorners: corner,
                                   uniformBottomCorners: .concentric(minimum: corner))
    }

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
                        .accessibilityAction(.escape) { presenter.dismissCurrent() }
                        .transition(reduceMotion ? .identity : .move(edge: .bottom))
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(presenter.isVisible)
        }
        .environment(\.partialSheets, presenter)
        .onChange(of: reduceMotion, initial: true) { _, enabled in
            presenter.reduceMotion = enabled
        }
    }
}

/// Fill and border are drawn from the same resolved corner styles at the
/// same size. The single final mask leaves the inner half of the stroke.
private struct BottomEdgeSurfaceStyle: ViewModifier {
    let shape: ConcentricRectangle
    let fill: SwiftUI.Color
    let stroke: SwiftUI.Color?

    func body(content: Content) -> some View {
        content
            .background { shape.fill(fill) }
            .overlay {
                if let stroke {
                    shape.stroke(stroke, lineWidth: 2).allowsHitTesting(false)
                }
            }
            .mask { shape.fill(SwiftUI.Color.black) }
    }
}

extension EnvironmentValues {
    @Entry var partialSheets: PartialSheetPresenter?
}

extension View {
    func partialSheetHost(_ presenter: PartialSheetPresenter) -> some View {
        modifier(PartialSheetHost(presenter: presenter))
    }

    func partialSheetSurface(onDismiss: @escaping () -> Void) -> some View {
        bottomEdgeSurface(shape: BottomEdgeSurface.sheetShape, fill: Style.Color.background,
                          stroke: Style.Color.separator)
            .draggableSheet(onDismiss: onDismiss)
            .padding(.horizontal, BottomEdgeSurface.gutter)
            .padding(.bottom, BottomEdgeSurface.gutter)
    }

    func bottomEdgeSurface(
        shape: ConcentricRectangle,
        fill: SwiftUI.Color,
        stroke: SwiftUI.Color? = nil
    ) -> some View {
        modifier(BottomEdgeSurfaceStyle(shape: shape, fill: fill, stroke: stroke))
    }
}

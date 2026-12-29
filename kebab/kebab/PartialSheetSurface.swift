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
        withAnimation(reduceMotion ? nil : Style.Animation.sheet, completionCriteria: .removed) {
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
        withAnimation(reduceMotion ? nil : Style.Animation.sheet) {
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
    @ObservedObject var notices: TransientNoticeCenter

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
                    Style.Color.sheetScrim
                        .ignoresSafeArea()
                        .onTapGesture { presenter.dismissCurrent() }
                        .accessibilityHidden(true)
                        .transition(reduceMotion ? .identity : .opacity)
                    presenter.content()
                        .overlay(alignment: .top) {
                            toast
                                .alignmentGuide(.top) { $0[.bottom] + Style.Spacing.x2 }
                        }
                        .accessibilityAction(.escape) { presenter.dismissCurrent() }
                        .transition(reduceMotion ? .identity : .move(edge: .bottom))
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(presenter.isVisible)
        }
        .overlay(alignment: .bottom) {
            if !presenter.isPresented {
                toast.padding(.bottom, 96)
            }
        }
        .environment(\.partialSheets, presenter)
        .onChange(of: reduceMotion, initial: true) { _, enabled in
            presenter.reduceMotion = enabled
        }
    }

    @ViewBuilder private var toast: some View {
        if let notice = notices.notice {
            FeedbackToast(text: notice.message, tone: notice.tone)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }
}

private struct PartialSheetChrome: ViewModifier {
    let onDismiss: () -> Void
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let contour = RoundedRectangle(cornerRadius: Style.Layout.partialSheetCornerRadius, style: .continuous)
        PixelAlignedSheetLayout(scale: displayScale) { content }
            .background {
                if reduceTransparency {
                    contour.fill(Style.Color.elevatedSurface)
                } else {
                    contour.fill(.regularMaterial)
                    contour.fill(Style.Color.elevatedSurface.opacity(0.72))
                }
            }
            .overlay {
                contour.strokeBorder(Style.Color.sheetBorder, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .clipShape(contour)
            .shadow(color: .black.opacity(0.14), radius: 14, y: 4)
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
}

extension View {
    func partialSheetHost(_ presenter: PartialSheetPresenter, notices: TransientNoticeCenter) -> some View {
        modifier(PartialSheetHost(presenter: presenter, notices: notices))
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

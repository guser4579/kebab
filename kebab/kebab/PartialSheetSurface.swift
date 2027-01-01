import SwiftUI
import UIKit

enum BottomEdgeSurface {
    static let gutter = Style.Spacing.x2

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
    private(set) var isAtRest = false
    private(set) var entranceHeight: CGFloat?
    private(set) var entranceFeedbackSequence = 0
    var reduceMotion = false

    private var motion: Animation {
        Style.Animation.contextualSheet(reduceMotion: reduceMotion)
    }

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

    func beginEntrance(_ id: UUID, height: CGFloat) {
        guard isDisplaying(id), !isAtRest, height.isFinite, height > 0 else { return }
        // Freeze the measured surface while the outer translation is running.
        // After it settles, forms can grow and follow the keyboard as before.
        entranceHeight = height
        withAnimation(motion, completionCriteria: .removed) {
            isAtRest = true
            entranceFeedbackSequence &+= 1
        } completion: { [weak self] in
            guard let self, isDisplaying(id), isAtRest else { return }
            entranceHeight = nil
        }
    }

    func dismissCurrent() {
        if let currentID { dismiss(currentID) }
    }

    func dismiss(_ id: UUID, after completion: (() -> Void)? = nil) {
        guard let current, current.id == id, isVisible else { return }
        resignKeyboard()
        withAnimation(motion, completionCriteria: .removed) {
            isVisible = false
            isAtRest = false
        } completion: { [weak self] in
            guard let self, self.current?.id == id else { return }
            self.entranceHeight = nil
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
            current.content(PartialSheetActions(
                visibility: { [weak self] in
                    guard let self, isDisplaying(current.id) else { return (false, false) }
                    return (true, isAtRest && entranceHeight == nil)
                },
                close: { [weak self] completion in
                    self?.dismiss(current.id, after: completion)
                }
            ))
            .id(current.id)
        }
    }

    private func show(_ request: Request) {
        resignKeyboard()
        // Mount the actual sheet before starting its motion. In particular,
        // a new request must not inherit the previous sheet's exit transaction.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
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
    fileprivate let visibility: () -> (displaying: Bool, readyForFocus: Bool)
    fileprivate let close: ((() -> Void)?) -> Void

    var isDisplaying: Bool { visibility().displaying }
    /// Automatic focus must follow the measured entrance. Bringing up a
    /// keyboard earlier would interrupt the host's height measurement.
    var isReadyForFocus: Bool { visibility().readyForFocus }

    func dismiss(after completion: (() -> Void)? = nil) {
        close(completion)
    }
}

private struct PartialSheetHost: ViewModifier {
    let presenter: PartialSheetPresenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var notices: TransientNoticeCenter
    @State private var displayEdge = SheetDisplayEdge()
    @State private var keyboardIsOnscreen = false

    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            // Only the foreground sheet follows its keyboard. Otherwise the
            // composer behind it rises too and leaves a second curved edge.
            content
                .ignoresSafeArea(presenter.isPresented ? .keyboard : [], edges: .bottom)
                .accessibilityHidden(presenter.isPresented)
                .allowsHitTesting(!presenter.isPresented)

            ZStack(alignment: .bottom) {
                if let id = presenter.currentID {
                    Style.Color.sheetScrim
                        .ignoresSafeArea()
                        .onTapGesture { presenter.dismissCurrent() }
                        .accessibilityHidden(true)
                        .opacity(presenter.isAtRest ? 1 : 0)

                    panel(id: id)
                        .id(id)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(presenter.isVisible && presenter.isAtRest)
        }
        .overlay(alignment: .bottom) {
            if !presenter.isPresented {
                toast.padding(.bottom, 96)
            }
        }
        .background {
            SheetEdgeProbe { displayEdge = $0 }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsOnscreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            keyboardIsOnscreen = false
        }
        .environment(\.partialSheets, presenter)
        .environment(\.sheetDisplayEdge, displayEdge)
        // The entrance transaction owns the feedback event. SwiftUI leaves
        // delivery to iOS, including its haptics and vibration settings.
        .sensoryFeedback(Style.Haptic.contextualSheetEntrance, trigger: presenter.entranceFeedbackSequence)
        .onChange(of: reduceMotion, initial: true) { _, enabled in
            presenter.reduceMotion = enabled
        }
    }

    private func panel(id: UUID) -> some View {
        MeasuredSheetPanel(
            presenter: presenter,
            id: id,
            windowBottom: displayEdge.windowBottom,
            keyboardIsOnscreen: keyboardIsOnscreen,
            reduceMotion: reduceMotion
        ) {
            toast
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

/// Capture the final layout before animating. Keep the panel's translation
/// independent of its contents and let each sheet choose its own height.
private struct MeasuredSheetPanel<Notice: View>: View {
    let presenter: PartialSheetPresenter
    let id: UUID
    let windowBottom: CGFloat
    let keyboardIsOnscreen: Bool
    let reduceMotion: Bool
    @ViewBuilder let notice: () -> Notice
    @State private var intrinsicContentReady = true

    var body: some View {
        let atRest = presenter.isAtRest
        let gutter = BottomEdgeSurface.gutter
        let measure = presenter.isDisplaying(id) && !atRest && intrinsicContentReady &&
            !keyboardIsOnscreen && windowBottom > 0
        presenter.content()
            .environment(\.sheetEntranceHeight, presenter.entranceHeight)
            .onPreferenceChange(SheetIntrinsicContentReady.self) { intrinsicContentReady = $0 }
            .background {
                SheetEntranceProbe(isActive: measure) { height in
                    guard intrinsicContentReady, !keyboardIsOnscreen else { return }
                    presenter.beginEntrance(id, height: height)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .padding([.horizontal, .bottom], gutter)
            .overlay(alignment: .top) {
                notice().alignmentGuide(.top) { $0[.bottom] + Style.Spacing.x2 }
            }
            // Keep the panel's escape action on its own accessibility group.
            // Otherwise SwiftUI can merge the sheet bounds into a child
            // primary button and give it a misleading activation point.
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { presenter.dismissCurrent() }
            .accessibilityHidden(!atRest)
            .visualEffect { surface, geometry in
                let frame = geometry.frame(in: .global)
                let travel = max(frame.height, windowBottom - frame.minY) + gutter
                return surface
                    .offset(y: atRest || reduceMotion ? 0 : travel)
                    .opacity(reduceMotion && !atRest ? 0 : 1)
            }
            .transition(.identity)
    }
}

private struct SheetIntrinsicContentReady: PreferenceKey {
    static let defaultValue = true

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        if !nextValue() { value = false }
    }
}

/// A naturally sized sheet viewport with one persistent scroll identity.
/// Its first proposal is compact while the scroll content lays out, and its
/// readiness prevents that provisional size becoming an entrance frame.
struct IntrinsicSheetScroll<Content: View>: View {
    var maximumHeight: CGFloat = .infinity
    @ViewBuilder let content: () -> Content
    @State private var contentHeight: CGFloat?

    var body: some View {
        ScrollView {
            content().onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                contentHeight = height
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxHeight: max(1, min(contentHeight ?? 1, maximumHeight)))
        .preference(key: SheetIntrinsicContentReady.self, value: contentHeight != nil)
    }
}

/// UIKit samples the actual layout on consecutive display ticks. The probe
/// runs during preparation only and restarts on each distinct presentation.
private struct SheetEntranceProbe: UIViewRepresentable {
    let isActive: Bool
    let onMeasure: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.onMeasure = onMeasure
        view.isActive = isActive
    }

    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.stop() }

    final class Probe: UIView {
        var onMeasure: ((CGFloat) -> Void)?
        var isActive = false {
            didSet {
                guard oldValue != isActive else { return }
                if isActive { start() } else { stop() }
            }
        }

        private var link: CADisplayLink?
        private var previous: CGRect?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { stop() }
            else if isActive { start() }
        }

        private func start() {
            guard window != nil, link == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(sample))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func stop() {
            link?.invalidate()
            link = nil
            previous = nil
        }

        @objc private func sample() {
            guard let window, !bounds.isEmpty else { return }
            let frame = convert(bounds, to: window)
            guard frame == previous else {
                previous = frame
                return
            }
            stop()
            onMeasure?(frame.height)
        }
    }
}

private struct SheetDisplayEdge: Equatable {
    var left: CGFloat = 0
    var right: CGFloat = 0
    var safeArea: CGFloat = 0
    var windowBottom: CGFloat = 0

    // Inset the physical lower corners concentrically. A square-cornered
    // display still gets the same smooth contour as the top of the sheet.
    static func insetRadius(_ radius: CGFloat) -> CGFloat {
        max(Style.Layout.partialSheetTopRadius, radius - BottomEdgeSurface.gutter)
    }
}

/// Resolves the physical window corners independently of the keyboard and
/// the moving sheet using UIKit's own concentric corner configuration.
private struct SheetEdgeProbe: UIViewRepresentable {
    let onResolve: (SheetDisplayEdge) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.cornerConfiguration = .uniformCorners(radius: .containerConcentric(minimum: 0))
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.onResolve = onResolve
    }

    final class Probe: UIView {
        var onResolve: ((SheetDisplayEdge) -> Void)?
        private var lastEdge: SheetDisplayEdge?

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window, !bounds.isEmpty else { return }
            let edge = SheetDisplayEdge(left: SheetDisplayEdge.insetRadius(effectiveRadius(corner: .bottomLeft)),
                                        right: SheetDisplayEdge.insetRadius(effectiveRadius(corner: .bottomRight)),
                                        safeArea: window.safeAreaInsets.bottom,
                                        windowBottom: window.bounds.maxY)
            guard edge != lastEdge else { return }
            lastEdge = edge
            DispatchQueue.main.async { [weak self] in
                guard let self, lastEdge == edge else { return }
                onResolve?(edge)
            }
        }
    }
}

private struct PartialSheetChrome: ViewModifier {
    let onDismiss: () -> Void
    @Environment(\.displayScale) private var displayScale
    @Environment(\.sheetDisplayEdge) private var displayEdge
    @Environment(\.sheetEntranceHeight) private var entranceHeight

    func body(content: Content) -> some View {
        let contour = contour(bleed: 0)
        let bleed = Style.Spacing.x2
        PixelAlignedSheetLayout(scale: displayScale, entranceHeight: entranceHeight) {
            content.padding(.bottom, max(0, displayEdge.safeArea - EntryPartialSheetMetrics.bottomInset))
        }
        .background {
            // Sample the same Plus glass inside its optical rim. Extend the
            // backing out of bounds and clip to the panel's actual silhouette.
            Color.clear
                .kebabGlass(in: self.contour(bleed: bleed))
                .glassEffectTransition(.identity)
                .padding(-bleed)
                .allowsHitTesting(false)
        }
        .clipShape(contour)
        .contentShape(contour)
        .draggableSheet(onDismiss: onDismiss)
    }

    private func contour(bleed: CGFloat) -> UnevenRoundedRectangle {
        let upper = Style.Layout.partialSheetTopRadius + bleed
        return UnevenRoundedRectangle(topLeadingRadius: upper,
                                      bottomLeadingRadius: displayEdge.left + bleed,
                                      bottomTrailingRadius: displayEdge.right + bleed,
                                      topTrailingRadius: upper, style: .continuous)
    }
}

private struct PixelAlignedSheetLayout: Layout {
    let scale: CGFloat
    let entranceHeight: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = subviews[0].sizeThatFits(proposal)
        // With the bottom edge anchored, whole-pixel height also aligns the
        // opposite edge when scaled text has fractional line heights.
        size.height = entranceHeight ?? (size.height * scale).rounded(.up) / scale
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}

extension EnvironmentValues {
    @Entry var partialSheets: PartialSheetPresenter?
    @Entry fileprivate var sheetDisplayEdge = SheetDisplayEdge()
    @Entry fileprivate var sheetEntranceHeight: CGFloat?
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

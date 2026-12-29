import SwiftUI

/// The grabber and header track a downward drag. A committed drag uses the
/// same exit as an outside tap. Starting above the body leaves long content
/// free to scroll and form controls free to handle their own gestures.
private struct DraggableSheetModifier: ViewModifier {
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var isDragging = false
    @State private var dragOffset: CGFloat = 0
    @State private var frame: CGRect = .zero
    @State private var isDismissing = false
    @State private var startedInHeader: Bool?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .offset(y: reduceMotion ? 0 : dragOffset)
            .simultaneousGesture(dragGesture)
            .onChange(of: isDragging) { _, dragging in
                if !dragging {
                    startedInHeader = nil
                    if !isDismissing, dragOffset != 0 {
                        withAnimation(reduceMotion ? nil : PartialSheetMotion.returnToRest) { dragOffset = 0 }
                    }
                }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { value in
                if startedInHeader == nil {
                    startedInHeader = (frame.minY...frame.minY + 72).contains(value.startLocation.y)
                }
                guard !isDismissing, startedInHeader == true,
                      value.translation.height > abs(value.translation.width) else { return }
                dragOffset = value.translation.height
            }
            .onEnded { value in
                guard !isDismissing, startedInHeader == true else { return }
                let threshold = max(74, min(frame.height * 0.25, 120))
                if value.translation.height > threshold ||
                    value.predictedEndTranslation.height > threshold * 1.8 {
                    isDismissing = true
                    onDismiss()
                }
            }
    }
}

extension View {
    func draggableSheet(onDismiss: @escaping () -> Void) -> some View {
        modifier(DraggableSheetModifier(onDismiss: onDismiss))
    }
}

//
//  PartialSheetSurface.swift
//  kebab
//

import SwiftUI

/// Partial sheets use a fixed radius. The menu's stationary feedback panel
/// retains its existing display-following shape.
enum BottomEdgeSurface {
    static var gutter: CGFloat { Style.Layout.partialSheetGutter }

    static var sheetShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Style.Layout.partialSheetCornerRadius, style: .continuous)
    }

    /// The shape for a container fixed to the bottom of a screen — the menu's
    /// feedback invitation. Same gutter and same bottom rule as a sheet, a
    /// restrained top corner of its own.
    static var fixedContainerShape: ConcentricRectangle {
        let corner = Edge.Corner.Style.fixed(Style.Layout.bottomContainerCornerRadius)
        return ConcentricRectangle(topLeadingCorner: corner, topTrailingCorner: corner,
                                   bottomLeadingCorner: .concentric(minimum: corner),
                                   bottomTrailingCorner: .concentric(minimum: corner))
    }
}

/// Paints a view as a bottom-edge surface: fill, mask, and border all taken
/// from the fixed container’s shape.
///
/// All three are the same shape value *rendered the same way* — as shape
/// views — and that is the whole point of this type. A `ConcentricRectangle`
/// only knows what to curve its bottom corners at when it is resolved against
/// the container shape; a plain `.background(color)` + `.clipShape(shape)`
/// pair resolves the surface's fill through a different path than the
/// rendered border does, and when the two disagree about the concentric
/// radius the fill spills past the border through the bottom corners. Fill,
/// mask, and border here cannot disagree, because there is one shape and one
/// way of drawing it.
///
/// `ConcentricRectangle` is not insettable, so a border is stroked at twice
/// its intended width and the mask — applied last, over the whole composite —
/// takes the outer half back. What is left is a hairline lying entirely
/// inside the same path the fill is cut to: `strokeBorder` semantics without
/// a second shape to approximate the first with. `stroke` is optional; a
/// surface that carries its own solid fill needs no outline to sit on.
struct BottomEdgeSurfaceStyle: ViewModifier {

    /// Visible border weight. Stroked at `2 ×` this and masked back down.
    private static let borderWidth: CGFloat = 1

    let shape: ConcentricRectangle
    let fill: SwiftUI.Color
    let stroke: SwiftUI.Color?

    func body(content: Content) -> some View {
        content
            .background { shape.fill(fill) }
            .overlay {
                if let stroke {
                    shape.stroke(stroke, lineWidth: Self.borderWidth * 2)
                }
            }
            .mask { shape.fill(SwiftUI.Color.black) }
    }
}

/// The one presentation treatment for Kebab's partial bottom sheets.
///
/// A partial sheet is a floating object: it hugs its content and sits the
/// `BottomEdgeSurface` gutter from the left, right, and bottom edges of the
/// screen, so the gap reads evenly on all three sides. Everything a partial
/// sheet needs to look and behave like a sheet lives here — surface, corners,
/// hairline, drag-to-dismiss, inset — so the treatment is owned in one place
/// rather than restated per screen.
///
/// Full-screen flows (composer, editor, collection pickers, rename) are a
/// different presentation entirely and deliberately never route through here:
/// they own the whole screen edge to edge, with an X/✓ header instead of a
/// grabber. `SheetGrabber` + this modifier is what makes a surface a partial
/// sheet; `.ignoresSafeArea(edges: [.top, .bottom])` is what makes one
/// full-screen.
///
/// The home indicator is cleared from inside the surface rather than by
/// floating the sheet higher: the sheet's own 32pt terminal inset below its
/// last control, plus the gutter, puts content above the indicator without
/// spending anything on the outside — so the visible gap below the sheet is
/// the gutter and only the gutter.
///
/// Hosts present a partial sheet exactly the way they always have: a
/// bottom-aligned `ZStack` that ignores the container's bottom safe area, so
/// the sheet can reach down past it and `.move(edge: .bottom)` still carries
/// the sheet fully offscreen.
struct PartialSheetSurface: ViewModifier {

    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        let shape = BottomEdgeSurface.sheetShape
        content
            .background { shape.fill(Style.Color.background) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Style.Color.separator, lineWidth: 1).allowsHitTesting(false) }
            .draggableSheet(
                bottomInset: BottomEdgeSurface.gutter,
                onDismiss: onDismiss
            )
            .padding(.horizontal, BottomEdgeSurface.gutter)
            // The same gutter on the bottom as on the sides. Keyboard
            // avoidance still moves the sheet as it always did; the sheet then
            // floats this same distance above the keyboard.
            .padding(.bottom, BottomEdgeSurface.gutter)
    }
}

extension View {
    /// Presents this content as a floating partial bottom sheet. `onDismiss`
    /// must be the same choreography the host's dim-layer tap uses.
    func partialSheetSurface(onDismiss: @escaping () -> Void) -> some View {
        modifier(PartialSheetSurface(onDismiss: onDismiss))
    }

    /// Paints this content as a bottom-edge surface — the shared fill/mask/
    /// border treatment partial sheets use — without a sheet's drag,
    /// transitions, or gutter. For surfaces that are *fixed* to the bottom of
    /// a screen rather than presented over it; the host owns the gutter and
    /// picks the shape, since a fixed container's top corners are not a
    /// sheet's.
    func bottomEdgeSurface(
        shape: ConcentricRectangle,
        fill: SwiftUI.Color,
        stroke: SwiftUI.Color? = nil
    ) -> some View {
        modifier(BottomEdgeSurfaceStyle(shape: shape, fill: fill, stroke: stroke))
    }
}

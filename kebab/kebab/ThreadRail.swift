import SwiftUI

enum ThreadRail {
    case origin
    case link
    case terminus

    var receives: Bool { self != .origin }
    var continues: Bool { self != .terminus }

    static func forChild(index: Int, of count: Int) -> ThreadRail {
        index == count - 1 ? .terminus : .link
    }

    static func focus(receives: Bool, continues: Bool) -> ThreadRail? {
        switch (receives, continues) {
        case (true, true): .link
        case (true, false): .terminus
        case (false, true): .origin
        case (false, false): nil
        }
    }
}

/// The author avatar is the row's anchor even when a sharer is above it or
/// when a reminder, media, or large text changes the rest of the geometry.
struct ThreadAvatarAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

enum ThreadRailGeometry {
    static let contentLeading: CGFloat = 40
    static let axis: CGFloat = Style.Layout.entryContentPadding - Style.Spacing.base
    static let dividerLeading: CGFloat = axis + 0.5

    static func node(for avatar: CGRect) -> CGPoint {
        CGPoint(x: axis, y: avatar.midY)
    }
}

extension View {
    func threadSpine(_ rail: ThreadRail?) -> some View {
        overlayPreferenceValue(ThreadAvatarAnchor.self) { anchor in
            if let rail, let anchor {
                GeometryReader { geometry in
                    let avatar = geometry[anchor]
                    let node = ThreadRailGeometry.node(for: avatar)
                    Path { path in
                        path.move(to: CGPoint(x: node.x, y: rail.receives ? 0 : node.y))
                        path.addLine(to: CGPoint(x: node.x, y: rail.continues ? geometry.size.height : node.y))
                        path.move(to: node)
                        path.addLine(to: CGPoint(x: avatar.minX, y: node.y))
                    }
                    .stroke(Style.Color.separator, lineWidth: 1)
                    Circle()
                        .fill(Style.Color.secondary)
                        .frame(width: 6, height: 6)
                        .position(node)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

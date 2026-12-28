import SwiftUI

struct ThreadAvatarAnchors: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]

    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { first, _ in first })
    }
}

enum ThreadRailGeometry {
    static let stroke = StrokeStyle(lineWidth: 1.5, lineCap: .round)
    static let avatarGap: CGFloat = 3

    static func connector(from parent: CGRect, to child: CGRect) -> Path {
        // Measure the gap to the painted edge, including the round cap.
        let inset = avatarGap + stroke.lineWidth / 2
        let start = CGPoint(x: parent.midX, y: parent.maxY + inset)
        let end = CGPoint(x: child.midX, y: child.minY - inset)
        guard end.y > start.y, !parent.isEmpty, !child.isEmpty else { return Path() }

        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }

    static func needsFocusReveal(contextHeight: CGFloat, viewportHeight: CGFloat) -> Bool {
        viewportHeight > 0 && contextHeight > viewportHeight * 0.5
    }
}

extension View {
    /// Only the ancestor path participates. The replies section sits outside
    /// this overlay and its sibling avatars can never become connector ends.
    func threadHistoryConnectors(nodes: [UUID]) -> some View {
        overlayPreferenceValue(ThreadAvatarAnchors.self) { anchors in
            GeometryReader { geometry in
                Path { path in
                    for (above, below) in zip(nodes, nodes.dropFirst()) {
                        guard let parent = anchors[above], let child = anchors[below] else { continue }
                        path.addPath(ThreadRailGeometry.connector(from: geometry[parent], to: geometry[child]))
                    }
                }
                .stroke(Style.Color.secondary.opacity(0.40), style: ThreadRailGeometry.stroke)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

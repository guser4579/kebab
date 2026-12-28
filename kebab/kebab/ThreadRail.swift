import SwiftUI

struct ThreadAvatarAnchors: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]

    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { first, _ in first })
    }
}

enum ThreadRailGeometry {
    /// Top-level replies share the entry's column. Deeper replies step in
    /// without letting long ancestor chains use up the reading width.
    static func leading(depth: Int) -> CGFloat {
        let level = max(1, min(depth, 4)) - 1
        return Style.Layout.entryContentPadding + CGFloat(level) * Style.Spacing.x4
    }

    static func connector(from parent: CGRect, to child: CGRect) -> Path {
        let start = CGPoint(x: parent.midX, y: parent.maxY + 0.5)
        let end = CGPoint(x: child.midX, y: child.minY - 0.5)
        let gap = end.y - start.y
        guard gap > 0, !parent.isEmpty, !child.isEmpty else { return Path() }

        var path = Path()
        path.move(to: start)
        let offset = end.x - start.x
        if offset != 0 {
            let direction: CGFloat = offset > 0 ? 1 : -1
            let radius = min(5, abs(offset) / 2, gap / 4)
            let turn = end.y - min(10, gap / 2)
            path.addLine(to: CGPoint(x: start.x, y: turn - radius))
            path.addQuadCurve(to: CGPoint(x: start.x + direction * radius, y: turn),
                              control: CGPoint(x: start.x, y: turn))
            path.addLine(to: CGPoint(x: end.x - direction * radius, y: turn))
            path.addQuadCurve(to: CGPoint(x: end.x, y: turn + radius),
                              control: CGPoint(x: end.x, y: turn))
        }
        path.addLine(to: end)
        return path
    }
}

extension View {
    /// Resolve both ends in the scroll content's coordinate space. Paths
    /// follow every layout pass, including when an outbox row is confirmed.
    func threadConnectors(nodes: [UUID]) -> some View {
        overlayPreferenceValue(ThreadAvatarAnchors.self) { anchors in
            GeometryReader { geometry in
                Path { path in
                    for (above, below) in zip(nodes, nodes.dropFirst()) {
                        guard let parent = anchors[above], let child = anchors[below] else { continue }
                        path.addPath(ThreadRailGeometry.connector(from: geometry[parent], to: geometry[child]))
                    }
                }
                .stroke(Style.Color.secondary.opacity(0.36), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

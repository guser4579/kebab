import SwiftUI
import Testing
@testable import kebab

struct ThreadRailTests {
    @Test("A tall history reveals the focus, while short context stays in view")
    func landing() {
        #expect(!ThreadRailGeometry.needsFocusReveal(contextHeight: 225, viewportHeight: 600))
        #expect(ThreadRailGeometry.needsFocusReveal(contextHeight: 480, viewportHeight: 600))
        #expect(!ThreadRailGeometry.needsFocusReveal(contextHeight: 480, viewportHeight: 0))
    }

    @Test("Paths stay strictly between actual avatars, including through long rows and deep nesting", arguments: [
        CGRect(x: 16, y: 82, width: 40, height: 40),
        CGRect(x: 16, y: 680, width: 40, height: 40),
        CGRect(x: 32, y: 82, width: 40, height: 40),
        CGRect(x: 64, y: 680, width: 52, height: 52),
        CGRect(x: 2, y: 135, width: 52, height: 52)
    ])
    func connectorGeometry(child: CGRect) {
        let parent = CGRect(x: 16, y: 16, width: 40, height: 40)
        let path = ThreadRailGeometry.connector(from: parent, to: child)
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case let .move(to: point), let .line(to: point):
                points.append(point)
            case let .quadCurve(to: point, control: control):
                points.append(contentsOf: [control, point])
            default:
                Issue.record("Unexpected path element")
            }
        }
        #expect(points.first == CGPoint(x: parent.midX, y: parent.maxY + 0.5))
        #expect(points.last == CGPoint(x: child.midX, y: child.minY - 0.5))
        #expect(points.allSatisfy { $0.y > parent.maxY && $0.y < child.minY })
        #expect(points.allSatisfy { (min(parent.midX, child.midX)...max(parent.midX, child.midX)).contains($0.x) })
        #expect(zip(points, points.dropFirst()).allSatisfy { $0.y <= $1.y })
        if parent.midX == child.midX { #expect(points.count == 2) }
    }

    @Test("No connector is invented for unresolved or overlapping avatar bounds")
    func unavailableNodes() {
        let parent = CGRect(x: 16, y: 16, width: 40, height: 40)
        #expect(ThreadRailGeometry.connector(from: parent, to: .zero).isEmpty)
        #expect(ThreadRailGeometry.connector(from: parent, to: parent.offsetBy(dx: 16, dy: 35)).isEmpty)
    }
}

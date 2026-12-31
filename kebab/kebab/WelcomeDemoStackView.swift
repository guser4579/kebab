import SwiftUI

/// A single complete story. No live entry, timer, or network dependency.
struct WelcomeDemoStackView: View {
  var body: some View {
    VStack(spacing: 12) {
      FerryBookshop()
        .frame(maxWidth: 196, maxHeight: 140)
      VStack(alignment: .leading, spacing: 12) {
        moment("Friday", "Blue door by the ferry?")
        moment("Sunday", "A bookshop. Open till six.")
          .padding(.leading, 16)
          .overlay(alignment: .leading) {
            Rectangle().fill(Style.Color.secondary.opacity(0.38)).frame(width: 1)
          }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "Example. Friday. Blue door by the ferry? Sunday. A bookshop. Open till six."
    )
    .allowsHitTesting(false)
  }

  private func moment(_ day: String, _ text: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(day).font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
      Text(text).font(Style.Typography.body()).foregroundStyle(Style.Color.primaryText)
    }
  }
}

/// A synthetic waterfront sketch. The blue pigment has no interactive role.
struct FerryBookshop: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  var body: some View {
    Canvas { ctx, size in
      ctx.scaleBy(x: size.width / 160, y: size.height / 116)
      let ink: GraphicsContext.Shading = .color(
        Style.Color.primaryText.opacity(contrast == .increased ? 1 : 0.86))
      let blue =
        scheme == .light
        ? Color(red: 0.23, green: 0.39, blue: 0.64) : Color(red: 0.54, green: 0.71, blue: 0.96)
      func line(_ points: [(Double, Double)], _ width: Double = 1.15) {
        var p = Path()
        for (i, pt) in points.enumerated() {
          let a = CGPoint(x: pt.0, y: pt.1)
          if i == 0 { p.move(to: a) } else { p.addLine(to: a) }
        }
        ctx.stroke(p, with: ink, style: .init(lineWidth: width, lineCap: .round, lineJoin: .round))
      }
      line([(5, 99), (46, 99), (51, 97), (110, 97), (116, 99), (155, 99)])
      line([(13, 92), (13, 48), (47, 31), (92, 31), (109, 49), (109, 97)])
      line([
        (8, 49), (39, 29), (52, 28), (53, 21), (61, 21), (61, 28), (93, 28), (114, 49), (83, 49),
        (66, 33), (49, 49), (8, 49),
      ])
      line([(49, 49), (49, 97)])
      line([(83, 49), (83, 97)])
      for i in 0..<5 {
        let x = Double(i) * 5 + 22
        line([(x, 47), (x + 23, 32)], 0.62)
      }
      for x: Double in [22, 91] {
        line([(x, 77), (x, 60), (x + 10, 60), (x + 10, 77), (x, 77)])
        line([(x + 5, 60), (x + 5, 77)], 0.8)
        line([(x, 68), (x + 10, 68)], 0.8)
      }
      var door = Path()
      door.move(to: .init(x: 57, y: 96))
      door.addLine(to: .init(x: 57, y: 66))
      door.addCurve(
        to: .init(x: 75, y: 66), control1: .init(x: 57, y: 54), control2: .init(x: 75, y: 54))
      door.addLine(to: .init(x: 75, y: 96))
      door.closeSubpath()
      ctx.fill(door, with: .color(blue))
      ctx.fill(Path(ellipseIn: .init(x: 70, y: 79, width: 2.4, height: 2.4)), with: .color(.white))
      line([(53, 100), (80, 100)])
      line([(50, 103), (83, 103)])
      line([(110, 81), (144, 81), (149, 78), (154, 78)])
      line([(118, 76), (143, 76), (148, 70), (114, 70), (118, 76)])
      line([(120, 70), (122, 65), (140, 65), (142, 70)])
      line([(128, 65), (128, 60), (132, 60), (132, 65)])
      for x: Double in [123, 129, 135] { line([(x, 68), (x + 2, 68)], 0.8) }
      line([(114, 86), (129, 86)])
      line([(132, 88), (152, 88)])
      line([(108, 21), (114, 22), (119, 25), (122, 21), (127, 19)])
      line([(131, 35), (136, 37), (140, 34), (145, 33)], 0.85)
      line([(18, 95), (14, 72), (10, 67)])
      line([(16, 85), (24, 80)])
      line([(17, 91), (6, 85)])
      line([(38, 97), (35, 84)])
      line([(37, 93), (44, 87)])
    }.aspectRatio(160.0 / 116.0, contentMode: .fit).accessibilityHidden(true)
  }
}

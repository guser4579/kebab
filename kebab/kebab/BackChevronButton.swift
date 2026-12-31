import SwiftUI

struct BackChevronButton: View {
    enum Footprint: Equatable {
        case compact, leadingColumn, fullTarget, search

        var width: CGFloat {
            self == .fullTarget || self == .search ? Style.Icon.actionHit : Style.Icon.grid
        }

        var height: CGFloat {
            self == .compact ? Style.Icon.grid : Style.Icon.actionHit
        }
    }

    var footprint: Footprint = .leadingColumn
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if footprint == .search {
                    SearchChevron()
                        .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .frame(width: SearchGeometry.chevronWidth, height: 15)
                        .padding(.leading, Style.Layout.entryContentPadding)
                        .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit, alignment: .leading)
                } else {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                }
            }
            .foregroundStyle(Style.Color.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .padding(.horizontal, (footprint.width - Style.Icon.actionHit) / 2)
        .padding(.vertical, (footprint.height - Style.Icon.actionHit) / 2)
    }
}

private struct SearchChevron: Shape {
    func path(in rect: CGRect) -> Path {
        let lineInset = 0.9
        let right = rect.maxX - lineInset
        return Path { path in
            path.move(to: CGPoint(x: right, y: rect.minY + lineInset))
            path.addLine(to: CGPoint(x: rect.minX + lineInset, y: rect.midY))
            path.addLine(to: CGPoint(x: right, y: rect.maxY - lineInset))
        }
    }
}

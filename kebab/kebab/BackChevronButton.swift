import SwiftUI

struct BackChevronButton: View {
    enum Footprint: Equatable {
        case compact, leadingColumn, fullTarget

        var width: CGFloat {
            self == .fullTarget ? Style.Icon.actionHit : Style.Icon.grid
        }

        var height: CGFloat {
            self == .compact ? Style.Icon.grid : Style.Icon.actionHit
        }
    }

    var footprint: Footprint = .leadingColumn
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(Style.Color.secondary)
                .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .padding(.horizontal, (footprint.width - Style.Icon.actionHit) / 2)
        .padding(.vertical, (footprint.height - Style.Icon.actionHit) / 2)
    }
}

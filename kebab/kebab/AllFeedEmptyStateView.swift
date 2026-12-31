import SwiftUI

/// Decorative fragments never enter the user's archive or accessibility order.
struct AllFeedEmptyStateView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geo in
            let tall = geo.size.height > 520 && typeSize <= .xLarge
            VStack(spacing: 20) {
                Spacer(minLength: 8)
                if tall {
                    FerryBookshop().frame(width: 134, height: 98)
                }
                Text("What’s something you’d normally text yourself?")
                    .font(Style.Typography.emptyStatePrompt())
                    .foregroundStyle(Style.Color.primaryText)
                    .lineSpacing(5)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 330)
                    .padding(.horizontal, typeSize.isAccessibilitySize ? 16 : 28)
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, min(geo.size.height * 0.16, 100))
            .background {
                if tall && !reduceTransparency {
                    ZStack {
                        fragment("the song in the taxi…", in: geo.size, x: 0.29, y: 0.14)
                        fragment("∗", in: geo.size, x: 0.82, y: 0.23)
                        fragment("that walk after rain", in: geo.size, x: 0.69, y: 0.73)
                        fragment("…", in: geo.size, x: 0.19, y: 0.66)
                    }
                    .accessibilityHidden(true)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func fragment(_ text: String, in size: CGSize, x: CGFloat, y: CGFloat) -> some View {
        Text(text).font(Style.Typography.mono(size: 13))
            .foregroundStyle(Style.Color.secondary.opacity(0.55))
            .position(x: size.width * x, y: size.height * y)
    }
}

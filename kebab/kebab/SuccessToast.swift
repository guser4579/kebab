import SwiftUI

struct SuccessToast: View {
    let text: String

    var body: some View {
        FeedbackToast(text: text, tone: .success)
    }
}

struct FeedbackToast: View {
    enum Tone {
        case neutral, success, error

        var foreground: SwiftUI.Color {
            switch self {
            case .neutral: Style.Color.primaryText
            case .success: Style.Color.successForeground
            case .error: Style.Color.errorForeground
            }
        }

        var background: SwiftUI.Color {
            switch self {
            case .neutral: Style.Color.composerBackground
            case .success: Style.Color.successBackground
            case .error: Style.Color.errorBackground
            }
        }

        var symbol: String? {
            switch self {
            case .neutral: nil
            case .success: "checkmark.circle.fill"
            case .error: "exclamationmark.circle.fill"
            }
        }
    }

    let text: String
    let tone: Tone

    var body: some View {
        HStack(spacing: 6) {
            if let symbol = tone.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)
            }

            Text(text)
                .font(Style.Typography.meta())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(tone.foreground)
        .padding(.vertical, Style.Spacing.x2)
        .padding(.horizontal, 14)
        .background(tone.background, in: Capsule())
        .padding(.horizontal, Style.Layout.entryContentPadding)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier(tone == .error ? "error-toast" : "success-toast")
    }
}

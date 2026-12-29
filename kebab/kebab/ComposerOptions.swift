import SwiftUI

nonisolated enum ComposerOption: String, CaseIterable {
    case richText, files, photos, camera

    var title: String {
        switch self {
        case .richText: "Rich text"
        case .files: "Files"
        case .photos: "Photos"
        case .camera: "Camera"
        }
    }

    var icon: String {
        switch self {
        case .richText: "file-02"
        case .files: "folder-01"
        case .photos: "image-03"
        case .camera: "camera-01"
        }
    }

    static let gap: CGFloat = 12
}

struct ComposerOptionsPresentation {
    let anchor: Anchor<CGRect>
    let offersRichText: Bool
    let select: (ComposerOption) -> Void
    let dismiss: () -> Void

    private var options: [ComposerOption] {
        ComposerOption.allCases.filter { offersRichText || $0 != .richText }
    }

    var panel: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                Button {
                    select(option)
                } label: {
                    HStack(spacing: Style.Spacing.x3) {
                        Icon(option.icon)
                            .accessibilityHidden(true)
                        Text(option.title)
                            .font(Style.Typography.body())
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("composer-option-\(option.rawValue)")
            }
        }
        .padding(.vertical, Style.Spacing.x2)
        .background {
            RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius)
                .fill(.regularMaterial)
                .environment(\.colorScheme, .dark)
                .overlay {
                    RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius)
                        .fill(.black.opacity(0.28))
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Composer options menu")
        .accessibilityIdentifier("composer-options-panel")
        .accessibilityAction(.escape, dismiss)
    }
}

struct ComposerOptionsPreference: PreferenceKey {
    static var defaultValue: ComposerOptionsPresentation? { nil }
    static func reduce(value: inout ComposerOptionsPresentation?, nextValue: () -> ComposerOptionsPresentation?) {
        value = nextValue() ?? value
    }
}

nonisolated struct ComposerOptionsMotion: Equatable {
    let reduceMotion: Bool

    var scale: CGFloat { reduceMotion ? 1 : 0.97 }
    var travel: CGFloat { reduceMotion ? 0 : Style.Spacing.base }

    var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: scale, anchor: .bottom)
                .combined(with: .offset(y: travel)).combined(with: .opacity),
            removal: .offset(y: travel).combined(with: .opacity)
        )
    }
}

extension View {
    func composerOptionsHost() -> some View {
        modifier(ComposerOptionsHost())
    }
}

private struct ComposerOptionsHost: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(ComposerOptionsPreference.self) { presentation in
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    if let presentation {
                        let composer = geometry[presentation.anchor]
                        Color.clear
                            .frame(height: max(0, composer.minY))
                            .contentShape(Rectangle())
                            .onTapGesture(perform: presentation.dismiss)
                            .accessibilityHidden(true)
                            .transition(.identity)

                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            ViewThatFits(in: .vertical) {
                                presentation.panel.fixedSize(horizontal: false, vertical: true)
                                ScrollView {
                                    presentation.panel
                                }
                                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                                .clipShape(RoundedRectangle(cornerRadius: Style.Layout.composerCapsuleRadius))
                            }
                            .frame(maxHeight: max(0, composer.minY - ComposerOption.gap))
                            Color.clear.frame(height: ComposerOption.gap).allowsHitTesting(false)
                        }
                        .frame(width: composer.width, height: max(0, composer.minY), alignment: .bottom)
                        .offset(x: composer.minX)
                        .transition(ComposerOptionsMotion(reduceMotion: reduceMotion).transition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .animation(Style.Animation.compactOverlay(open: presentation != nil,
                                                          reduceMotion: reduceMotion),
                           value: presentation != nil)
            }
        }
    }
}

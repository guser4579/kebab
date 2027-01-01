import SwiftUI

enum FullScreenPresentation {
    static func transition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .identity : .move(edge: .bottom)
    }

    @MainActor
    static func dismiss<Item: Identifiable>(
        id: Item.ID,
        isVisible: Binding<Bool>,
        item: Binding<Item?>,
        reduceMotion: Bool,
        afterCleanup: @escaping () -> Void = {}
    ) {
        guard isVisible.wrappedValue, item.wrappedValue?.id == id else { return }
        withAnimation(Style.Animation.fullScreen(reduceMotion: reduceMotion), completionCriteria: .removed) {
            isVisible.wrappedValue = false
        } completion: {
            guard !isVisible.wrappedValue, item.wrappedValue?.id == id else { return }
            item.wrappedValue = nil
            afterCleanup()
        }
    }
}

extension View {
    func kebabFullScreenSurface() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Style.Color.background)
            .ignoresSafeArea(.container, edges: [.top, .bottom])
    }

    /// Out of sight and out of reach behind a full-screen editor. It vanishes on
    /// the tap, inside that tap's slide animation, and only the return fades.
    func hiddenBehindFullScreen(_ hidden: Bool, accessibilityCovered: Bool = false) -> some View {
        opacity(hidden ? 0 : 1)
            .animation(hidden ? nil : .easeOut(duration: 0.15), value: hidden)
            // Not allowsHitTesting: that disables the text view underneath, which
            // resigns it and drops the keyboard before the hand-off can happen.
            .overlay {
                if hidden {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {}
                }
            }
            .accessibilityElement(children: (hidden || accessibilityCovered) ? .ignore : .contain)
            .accessibilityHidden(hidden || accessibilityCovered)
    }
}

import SwiftUI
import Testing
import UIKit
@testable import kebab

@Suite @MainActor
struct PremiumSystemTests {
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func semanticTextRetainsContrast(appearance: UIUserInterfaceStyle) throws {
        let traits = UITraitCollection(userInterfaceStyle: appearance)
        let pairs = [
            (Style.Color.secondary, Style.Color.background),
            (Style.Color.secondary, Style.Color.elevatedSurface),
            (Style.Color.tertiary, Style.Color.elevatedSurface),
            (Style.Color.reminder, Style.Color.background),
            (Style.Color.resurface, Style.Color.background),
            (Style.Color.successForeground, Style.Color.successBackground),
            (Style.Color.errorForeground, Style.Color.errorBackground),
            (Style.Color.disabledForeground, Style.Color.disabledBackground),
            (Style.Color.destructive, Style.Color.elevatedSurface),
        ]
        for (foreground, background) in pairs {
            let first = try luminance(UIColor(foreground).resolvedColor(with: traits))
            let second = try luminance(UIColor(background).resolvedColor(with: traits))
            #expect((max(first, second) + 0.05) / (min(first, second) + 0.05) >= 4.5)
        }
        let editorText = try luminance(Style.Color.secondaryUIColor.resolvedColor(with: traits))
        let viewText = try luminance(UIColor(Style.Color.secondary).resolvedColor(with: traits))
        #expect(abs(editorText - viewText) < 0.001)
    }

    @Test func staleFullScreenDismissalCannotClearTheNewPresentation() {
        struct PresentedItem: Identifiable {
            let id = UUID()
        }

        let stale = PresentedItem()
        let current = PresentedItem()
        var item: PresentedItem? = current
        var visible = true
        var cleanups = 0
        let itemBinding = Binding(get: { item }, set: { item = $0 })
        let visibility = Binding(get: { visible }, set: { visible = $0 })

        FullScreenPresentation.dismiss(id: stale.id, isVisible: visibility, item: itemBinding,
                                       reduceMotion: true) { cleanups += 1 }
        #expect(visible)
        #expect(item?.id == current.id)
        #expect(cleanups == 0)

        FullScreenPresentation.dismiss(id: current.id, isVisible: visibility, item: itemBinding,
                                       reduceMotion: true) { cleanups += 1 }
        #expect(!visible)
        #expect(item == nil)
        #expect(cleanups == 1)
    }

    private func luminance(_ color: UIColor) throws -> CGFloat {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        try #require(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

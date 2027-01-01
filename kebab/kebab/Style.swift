//
//  Style.swift
//  MicromsgiOS
//
//  Micromsg Visual System v2 — single source of truth for colors, typography, spacing, icons, layout, animation.
//

import SwiftUI
import UIKit

enum Style {

    // MARK: - Colors ("Greige & Azure" system, dynamic light/dark)

    // Warm near-neutral surfaces; ink is the action color (black pill in
    // light, bone in dark); azure is spent exactly once per screen on links;
    // amber/pink counters are the only other color. Every token resolves per
    // color scheme so the static API works unchanged in all views.
    enum Color {
        private static func uiColor(light: String, dark: String) -> UIColor {
            let light = UIColor(hex: light)
            let dark = UIColor(hex: dark)
            return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
        }

        private static func dynamic(light: String, dark: String) -> SwiftUI.Color {
            SwiftUI.Color(uiColor(light: light, dark: dark))
        }

        /// Background (app)
        static let background = dynamic(light: "F4F3F0", dark: "111112")
        /// Primary text (entries + header title)
        static let primaryText = SwiftUI.Color(primaryTextUIColor)
        /// Secondary text and informational icons, including on elevated surfaces.
        static let secondary = SwiftUI.Color(secondaryUIColor)
        /// Input hints and similarly subordinate but still readable content.
        static let tertiary = SwiftUI.Color(tertiaryUIColor)
        /// Separator/divider
        static let separator = dynamic(light: "E7E5E1", dark: "232324")
        /// Elevated surfaces and the tint for Liquid Glass.
        static let elevatedSurface = SwiftUI.Color(composerBackgroundUIColor)
        static let composerBackground = elevatedSurface
        /// Composer send / primary action fill — ink in light, bone in dark
        static let composerSend = SwiftUI.Color(composerSendUIColor)
        /// Glyph/label on top of a composerSend fill
        static let composerSendForeground = dynamic(light: "FFFFFF", dark: "111112")
        /// Link-card title text + link glyph tint — the single azure moment per screen
        static let linkAccent = dynamic(light: "0068B4", dark: "2AA2FF")
        static let reminder = linkAccent
        static let activityAccent = linkAccent
        static let unreadBellIndicator = SwiftUI.Color(red: 0.976, green: 0.259, blue: 0.239)
        static let icon = secondary
        static let selectedBackground = composerSend
        static let selectedForeground = composerSendForeground
        static let searchShortcutBackground = dynamic(light: "161718", dark: "30302E")
        static let disabledBackground = dynamic(light: "E5E2DA", dark: "30302E")
        static let disabledForeground = dynamic(light: "625F58", dark: "ADA9A0")
        static let sheetScrim = SwiftUI.Color.black.opacity(0.26)
        static let errorBackground = dynamic(light: "F8E5E7", dark: "3A2227")
        static let errorForeground = dynamic(light: "A42039", dark: "FF9DA9")
        static let mediaControlBackground = SwiftUI.Color.black.opacity(0.76)
        static let mediaControlForeground = SwiftUI.Color.white
        /// Destructive actions (e.g. delete)
        static let destructive = dynamic(light: "C42B44", dark: "FF6478")
        /// Success feedback surface (transient toasts) — pale green in light,
        /// a muted deep green in dark so the toast sits in the room instead
        /// of glowing against it.
        static let successBackground = dynamic(light: "E6F0E4", dark: "1E271F")
        /// Success feedback content (text + check) on successBackground.
        static let successForeground = dynamic(light: "316C3D", dark: "9DCB9F")
        /// Resurface indicator
        static let resurface = dynamic(light: "9C4F12", dark: "F0A868")
        /// Fire indicator
        static let fire = dynamic(light: "E36D9A", dark: "F49CC0")

        /// Search Explore tiles ONLY — never use these anywhere else.
        ///
        /// Every hue is one OKLCH recipe, so the ten read as one family; only
        /// the hue angle changes (chroma pulled in where sRGB clips). Derive
        /// any future hue the same way:
        ///   fill light  L 0.905  C 0.038      fill dark  L 0.300  C 0.042
        ///   mark light  L 0.52   C 0.13       mark dark  L 0.77   C 0.12
        /// Hues: violet 310 · indigo 280 · azure 248 · sky 215 · teal 185 ·
        /// green 150 · olive 122 · lemon 95 · amber 62 · pink 358.
        /// Titles stay primaryText (≥ 11.6:1 on every fill); marks hold
        /// ≥ 3.9:1 light / ≥ 6.3:1 dark.
        enum Tile {
            static func fill(_ color: SearchTileColor) -> SwiftUI.Color {
                switch color {
                case .violet: return dynamic(light: "E7D9F3", dark: "34283E")
                case .indigo: return dynamic(light: "DADEF9", dark: "2A2B43")
                case .azure:  return dynamic(light: "CDE3F8", dark: "1C3042")
                case .sky:    return dynamic(light: "C4E7F0", dark: "10333B")
                case .teal:   return dynamic(light: "C5E8E3", dark: "103531")
                case .green:  return dynamic(light: "CFE7D3", dark: "1E3422")
                case .olive:  return dynamic(light: "DBE4C9", dark: "2A3119")
                case .lemon:  return dynamic(light: "E7E0C4", dark: "342E14")
                case .amber:  return dynamic(light: "F3DBC7", dark: "3D2917")
                case .pink:   return dynamic(light: "F6D6DF", dark: "3F252E")
                }
            }

            static func mark(_ color: SearchTileColor) -> SwiftUI.Color {
                switch color {
                case .violet: return dynamic(light: "8050A0", dark: "CC9EED")
                case .indigo: return dynamic(light: "5C5DB1", dark: "A5ACFE")
                case .azure:  return dynamic(light: "166DAF", dark: "73BAFD")
                case .sky:    return dynamic(light: "00768A", dark: "3FC7E4")
                case .teal:   return dynamic(light: "007A70", dark: "3FCDBE")
                case .green:  return dynamic(light: "1D7D3E", dark: "79CA8B")
                case .olive:  return dynamic(light: "5D7300", dark: "A7C066")
                case .lemon:  return dynamic(light: "7C6702", dark: "CCB352")
                case .amber:  return dynamic(light: "995600", dark: "EBA25F")
                case .pink:   return dynamic(light: "A14469", dark: "F293B4")
                }
            }
        }

        // UIKit-facing dynamics for the UITextView-backed editors.
        static let composerBackgroundUIColor = uiColor(light: "FFFFFF", dark: "1A1A1B")
        static let secondaryUIColor = uiColor(light: "605E58", dark: "A5A29B")
        static let tertiaryUIColor = uiColor(light: "68655E", dark: "938F86")
        static let primaryTextUIColor = uiColor(light: "161718", dark: "F0EFEC")
        static let composerSendUIColor = primaryTextUIColor
    }

    // MARK: - Typography

    enum Typography {
        /// Header title "kebab": JetBrains Mono NL, bold, 18pt, 24pt line height
        static func headerTitle() -> Font {
            .custom("JetBrainsMonoNL-Bold", size: 18)
        }
        /// Auth welcome wordmark: same mono face as the feed header but
        /// sized for the hero art — deliberately independent of headerTitle.
        static func authWordmark() -> Font {
            .custom("JetBrainsMonoNL-Bold", size: 24)
        }
        /// Entry body: Inter regular, 16pt, 24pt line height
        static func body() -> Font {
            .custom("Inter-Regular", size: 16)
        }
        /// Timestamp/overline, reply count: Inter regular, 14pt, 24pt line height, use secondary color
        static func meta() -> Font {
            .custom("Inter-Regular", size: 14)
        }
        /// Composer placeholder: Inter medium, 16pt, 24pt line height, use secondary color
        static func composerPlaceholder() -> Font {
            .custom("Inter-Medium", size: 16)
        }
        /// Composer active text: Inter regular, 16pt, 24pt line height, use primary color
        static func composerText() -> Font {
            .custom("Inter-Regular", size: 16)
        }
        /// Link card text: Inter medium, 14pt, underlined, use primary color
        static func linkCard() -> Font {
            .custom("Inter-Medium", size: 14)
        }
        /// Auth screen titles: Inter extra bold, 24pt, 32pt line height
        static func authTitle() -> Font {
            .custom("Inter-ExtraBold", size: 24)
        }
        /// Auth button labels: Inter semibold, 16pt, 24pt line height
        static func authButton() -> Font {
            .custom("Inter-SemiBold", size: 16)
        }
        /// Empty state title: Inter extra bold, 16pt, 24pt line height
        static func emptyStateTitle() -> Font {
            .custom("Inter-ExtraBold", size: 16)
        }
        /// Annotation voice (glyph fields, whisper fragments in empty
        /// states). Inter like all interface text — the atmospheric role
        /// survives in size and tone, not in a second typeface.
        static func mono(size: CGFloat) -> Font {
            .custom("Inter-Regular", size: size)
        }
        /// Pill/chip label — the app-wide selected-pill rule: a modest weight
        /// bump on selection (medium vs regular), same 14pt size. Used by the
        /// feed's sub-collection chips and Search's collection-filter pills.
        static func pill(selected: Bool) -> Font {
            selected ? .custom("Inter-Medium", size: 14) : meta()
        }

        /// The interface face at an explicit size, for the handful of spots
        /// that size type outside the semantic tokens. One place knows the
        /// family is Inter; call sites stay semantic about size and weight.
        enum FaceWeight {
            case regular, medium, semibold, extrabold, italic, semiboldItalic

            var fontName: String {
                switch self {
                case .regular: return "Inter-Regular"
                case .medium: return "Inter-Medium"
                case .semibold: return "Inter-SemiBold"
                case .extrabold: return "Inter-ExtraBold"
                case .italic: return "Inter-Italic"
                case .semiboldItalic: return "Inter-SemiBoldItalic"
                }
            }
        }

        static func face(_ size: CGFloat, _ weight: FaceWeight = .regular) -> Font {
            .custom(weight.fontName, size: size)
        }

        /// UIKit twin for the UITextView-backed editors.
        static func unscaledFaceUIFont(_ size: CGFloat, _ weight: FaceWeight = .regular) -> UIFont {
            UIFont(name: weight.fontName, size: size) ?? .systemFont(ofSize: size)
        }

        static func faceUIFont(_ size: CGFloat, _ weight: FaceWeight = .regular,
                               compatibleWith traits: UITraitCollection? = nil) -> UIFont {
            UIFontMetrics(forTextStyle: .body).scaledFont(
                for: unscaledFaceUIFont(size, weight), compatibleWith: traits
            )
        }

        static let bodyLineHeight: CGFloat = 24
        static let metaLineHeight: CGFloat = 24

        struct BodyTextModifier: ViewModifier {
            func body(content: Content) -> some View {
                content
                    .font(Typography.body())
                    .lineSpacing(Typography.bodyLineHeight - 16)
            }
        }

        struct MetaTextModifier: ViewModifier {
            func body(content: Content) -> some View {
                content
                    .font(Typography.meta())
                    .lineSpacing(Typography.metaLineHeight - 14)
            }
        }

        static func bodyText() -> BodyTextModifier {
            BodyTextModifier()
        }

        static func metaText() -> MetaTextModifier {
            MetaTextModifier()
        }
    }

    // MARK: - Spacing (base unit 4pt)

    enum Spacing {
        static let base: CGFloat = 4
        static let x2: CGFloat = 8
        static let x3: CGFloat = 12
        static let x4: CGFloat = 16
        /// Timestamp row above body
        static let timestampAboveBody: CGFloat = base
        /// Reply icon row below body
        static let replyBelowBody: CGFloat = x3
        /// Reply count below reply icon row
        static let replyCountBelowIcon: CGFloat = x2
        /// Gap after a posted body and before its first photo gallery.
        static let bodyToPhotoGallery: CGFloat = x2
        /// Equal space before and after the visible reaction group.
        static let reactionGroup: CGFloat = base
        static let reactionPillPadding: CGFloat = 6
        /// Composer inner padding vertical
        static let composerPaddingVertical: CGFloat = x3
        /// Composer inner padding left
        static let composerPaddingLeft: CGFloat = x4
        /// Composer text right margin from action button
        static let composerTextMarginRight: CGFloat = x3
        /// Composer action button inset from edges
        static let composerButtonInset: CGFloat = 6
        /// Empty state container margin (all four sides)
        static let emptyStateMargin: CGFloat = 24
    }

    // MARK: - Icon

    enum Icon {
        /// Standard icon grid used throughout the app
        static let grid: CGFloat = 24
        /// Default glyph size inside the grid
        static let glyph: CGFloat = 21
        static let actionHit: CGFloat = 44
        /// Smaller glyph used for optical balance (ellipsis etc)
        static let glyphSmall: CGFloat = 16
    }

    // MARK: - Layout

    enum Layout {
        /// Entry content padding on all sides
        static let entryContentPadding: CGFloat = 16
        /// Single-line composer height
        static let composerSingleLineHeight: CGFloat = 48
        /// Multi-line composer max height = 40% of available (computed in view)
        static let composerMaxHeightFraction: CGFloat = 0.40
        /// Action button (mic/send) size
        static let actionButtonSize: CGFloat = 36
        /// Capsule radius when single-line (height/2)
        static var composerCapsuleRadius: CGFloat { composerSingleLineHeight / 2 }
        /// Constant bottom reserve the feed keeps for the floating composer.
        /// Deliberately fixed: composer growth, focus, the quick-action strip,
        /// and the keyboard must never change the feed's scroll insets.
        static let feedBottomReserve: CGFloat = composerSingleLineHeight
        /// Multi-line composer corner radius
        static let composerMultiLineRadius: CGFloat = 24
        /// Link card height
        static let linkCardHeight: CGFloat = 44
        /// Link card corner radius (compact / icon-only variants)
        static let linkCardCornerRadius: CGFloat = 12
        /// Link card corner radius for previews that include a thumbnail
        /// image — the large surface earns a softer corner.
        static let linkCardThumbnailCornerRadius: CGFloat = linkCardCornerRadius + 4

        /// Offset from the physical top used by the custom page headers.
        static let pageHeaderTopOffset: CGFloat = 60
        /// Default title rail height. Longer titles and scaled text grow above it.
        static let pageHeaderRowHeight: CGFloat = 24

        /// Keep the established control footprint and add the body line's growth.
        static func composerControlHeight(bodyLineHeight: CGFloat, defaultLineHeight: CGFloat) -> CGFloat {
            Icon.actionHit + max(0, ceil(bodyLineHeight) - ceil(defaultLineHeight))
        }

        /// Shared upper contour for contextual sheets. The window supplies the lower radius.
        static let partialSheetTopRadius: CGFloat = 22
        /// Radius of the top corners of a container *fixed* to the bottom of
        /// a screen rather than presented over it — the menu's feedback
        /// invitation. Deliberately far short of the minimum sheet radius:
        /// a sheet's top edge announces a modal arriving, while a fixed
        /// container is only ever furniture, and at a sheet's radius a 72pt
        /// strip reads as a sheet that failed to open. One step up from the
        /// 16pt menu groups it sits below, so it still reads as their
        /// relative rather than as a different kind of object.
        static let bottomContainerCornerRadius: CGFloat = 24
    }

    // MARK: - Animation

    enum Animation {
        static func contextualSheet(reduceMotion: Bool) -> SwiftUI.Animation {
            reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.25)
        }
        static let sheetReturn = SwiftUI.Animation.spring(duration: 0.3, bounce: 0.12)

        static let verticalRevealDuration: Double = 0.2

        /// The native ease-out timing curve sampled by the inline reveal's
        /// frame clock. Apple defines ease-out as cubic Bézier (0, 0, 0.58, 1).
        static func verticalRevealProgress(_ time: Double) -> CGFloat {
            if time <= 0 { return 0 }
            if time >= 1 { return 1 }
            var lower = 0.0
            var upper = 1.0
            for _ in 0..<14 {
                let t = (lower + upper) / 2
                let x = 3 * (1 - t) * t * t * 0.58 + t * t * t
                if x < time { lower = t }
                else { upper = t }
            }
            let t = (lower + upper) / 2
            return t * t * (3 - 2 * t)
        }

        static func fullScreen(reduceMotion: Bool) -> SwiftUI.Animation? {
            reduceMotion ? nil : .easeOut(duration: 0.25)
        }

        static func feedback(reduceMotion: Bool) -> SwiftUI.Animation? {
            reduceMotion ? nil : .easeOut(duration: 0.2)
        }

        static func reactionChange(reduceMotion: Bool) -> SwiftUI.Animation? {
            reduceMotion ? nil : .easeOut(duration: 0.14)
        }

        /// Mic ↔ send transition: no spring, easeInOut 0.2–0.25s
        static let composerStateDuration: Double = 0.22
        static var composerState: SwiftUI.Animation {
            .easeInOut(duration: composerStateDuration)
        }

        static func compactOverlay(open: Bool, reduceMotion: Bool) -> SwiftUI.Animation {
            if reduceMotion || !open { return .easeOut(duration: composerStateDuration) }
            return .spring(duration: 0.32, bounce: 0.16)
        }
    }

    enum Haptic {
        static let contextualSheetEntranceIntensity = 0.80
        static var contextualSheetEntrance: SensoryFeedback {
            .impact(flexibility: .soft, intensity: contextualSheetEntranceIntensity)
        }
    }

    // MARK: - Timestamp

    enum Timestamp {
        private static let absoluteFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "MM/dd/yy • h:mma"
            f.amSymbol = "am"
            f.pmSymbol = "pm"
            return f
        }()

        /// Full absolute string for `date` using the app-standard format.
        /// Use on dedicated detail screens where a static, precise timestamp is preferred.
        static func absolute(for date: Date) -> String {
            absoluteFormatter.string(from: date)
        }

        private static let sourceDateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateStyle = .medium
            f.timeStyle = .none
            return f
        }()

        /// Date an imported source was published ("Aug 20, 2026").
        ///
        /// Deliberately a different shape from `absolute(for:)`: an entry
        /// carrying a rich source shows two timestamps — when the user saved
        /// it, and when the source was made — and they must not read as the
        /// same kind of fact.
        static func sourceDate(for date: Date) -> String {
            sourceDateFormatter.string(from: date)
        }

        /// Compact relative string for `date`.
        /// Pass `relativeTo` from a `TimelineView` context for live updates;
        /// defaults to `Date()` for one-shot use.
        ///
        /// - < 1 min  → "right now"
        /// - 1–59 min → "1m" … "59m"
        /// - 1–23 h   → "1h" … "23h"
        /// - ≥ 1 d    → "1d", "2d", … (counts up indefinitely)
        static func relative(for date: Date, relativeTo now: Date = Date()) -> String {
            let age = max(0, now.timeIntervalSince(date))
            switch age {
            case ..<60:
                return "right now"
            case ..<3_600:
                return "\(Int(age / 60))m"
            case ..<86_400:
                return "\(Int(age / 3_600))h"
            default:
                return "\(Int(age / 86_400))d"
            }
        }
    }
}

// MARK: - Glass

extension View {
    /// Kebab's Liquid Glass: content shows through, with a subtle tint that
    /// keeps text on it legible in dark mode without going opaque.
    func kebabGlass<S: Shape>(in shape: S) -> some View {
        modifier(KebabGlass(shape: shape))
    }
}

private struct KebabGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(Style.Color.elevatedSurface, in: shape)
        } else {
            content.glassEffect(.regular.tint(Style.Color.elevatedSurface.opacity(0.5)), in: shape)
        }
    }
}

// MARK: - Color hex initializers

extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
}

extension SwiftUI.Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

import Combine
import SwiftUI

enum FormattingAction {
    case list(MarkupEditing.ListAction)
    case inline(MarkupEditing.InlineAction)
    case indent
    case outdent
}

@MainActor
final class FormattingBarModel: ObservableObject {
    @Published var active = MarkupEditing.ActiveFormats()
    var perform: (FormattingAction) -> Void = { _ in }
}

struct FormattingBar: View {
    @ObservedObject var model: FormattingBarModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                button("check-list", "Checklist", selected: model.active.checklist, action: .list(.checklist))
                button("left-to-right-list-bullet", "Bullets", selected: model.active.bullet, action: .list(.bullet))
                button("left-to-right-list-number", "Numbers", selected: model.active.numbered, action: .list(.numbered))
                divider
                button("text-bold", "Bold", selected: model.active.bold, enabled: model.active.hasSelection, action: .inline(.bold))
                button("text-italic", "Italic", selected: model.active.italic, enabled: model.active.hasSelection, action: .inline(.italic))
                button("text-strikethrough", "Strikethrough", selected: model.active.strikethrough,
                       enabled: model.active.hasSelection, action: .inline(.strikethrough))
                divider
                button("text-indent-more", "Indent", enabled: model.active.canIndent, action: .indent)
                button("text-indent-less", "Outdent", enabled: model.active.canIndent, action: .outdent)
            }
            .padding(.horizontal, Style.Spacing.base)
            .padding(.vertical, Style.Spacing.base)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .clipShape(Capsule())
        .background { Color.clear.kebabGlass(in: Capsule()) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Text formatting")
        .accessibilityIdentifier("composer-formatting-bar")
    }

    private var divider: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(width: 1, height: 20)
            .padding(.horizontal, Style.Spacing.base)
            .accessibilityHidden(true)
    }

    private func button(_ icon: String, _ label: String, selected: Bool = false, enabled: Bool = true,
                        action: FormattingAction) -> some View {
        Button {
            model.perform(action)
        } label: {
            Icon(icon)
                .foregroundStyle(Style.Color.primaryText)
                .frame(width: 36, height: 36)
                .background {
                    if selected {
                        Circle().fill(Style.Color.primaryText.opacity(0.12))
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

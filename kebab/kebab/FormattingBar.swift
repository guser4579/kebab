//
//  FormattingBar.swift
//  kebab
//
//  Shared formatting controls for capture and editing a posted entry.
//

import Combine
import SwiftUI
import UIKit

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
    var compact = false
    var integrated = false

    static let capsuleHeight: CGFloat = 52
    static let keyboardGap: CGFloat = 8

    private let buttonSize: CGFloat = 44

    var body: some View {
        ViewThatFits(in: .horizontal) {
            buttons(flexible: true)
            ScrollView(.horizontal, showsIndicators: false) {
                buttons(flexible: false)
            }
        }
        .frame(height: Self.capsuleHeight)
        .clipShape(Capsule())
        .background {
            if !compact && !integrated { Color.clear.kebabGlass(in: Capsule()) }
        }
    }

    private func buttons(flexible: Bool) -> some View {
        HStack(spacing: 0) {
            button("check-list", "Checklist", isActive: model.active.checklist, flexible) { .list(.checklist) }
            button("left-to-right-list-bullet", "Bullets", isActive: model.active.bullet, flexible) { .list(.bullet) }
            button("left-to-right-list-number", "Numbers", isActive: model.active.numbered, flexible) { .list(.numbered) }
            divider
            button("text-bold", "Bold", isActive: model.active.bold, isEnabled: model.active.hasSelection, flexible) { .inline(.bold) }
            button("text-italic", "Italic", isActive: model.active.italic, isEnabled: model.active.hasSelection, flexible) { .inline(.italic) }
            if !compact {
                Menu {
                    Button("Indent") { model.perform(.indent) }.disabled(!model.active.canIndent)
                    Button("Outdent") { model.perform(.outdent) }.disabled(!model.active.canIndent)
                    Button("Strikethrough") { model.perform(.inline(.strikethrough)) }
                        .disabled(!model.active.hasSelection)
                } label: {
                    Icon("ellipsis", glyphSize: Style.Icon.glyphSmall)
                        .foregroundStyle(Style.Color.secondary)
                        .frame(minWidth: buttonSize, maxWidth: flexible ? .infinity : buttonSize)
                        .frame(height: buttonSize)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More formatting")
            }
        }
        .padding(.horizontal, integrated ? 0 : Style.Spacing.x4)
    }

    private var divider: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(width: 1, height: 20)
    }

    private func button(
        _ icon: String,
        _ label: String,
        isActive: Bool = false,
        isEnabled: Bool = true,
        _ flexible: Bool,
        action: @escaping () -> FormattingAction
    ) -> some View {
        Button {
            model.perform(action())
        } label: {
            Icon(icon)
                .foregroundColor(Style.Color.primaryText)
                .frame(width: 36, height: 36)
                .background {
                    if isActive {
                        Capsule().fill(Style.Color.primaryText.opacity(0.12))
                    }
                }
                .frame(minWidth: buttonSize, maxWidth: flexible ? .infinity : buttonSize)
                .frame(height: buttonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

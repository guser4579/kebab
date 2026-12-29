import SwiftUI

/// nil selects the current feed scope until the writer makes an explicit
/// choice, including an unfiled entry.
nonisolated enum ComposerCollectionChoice: Equatable {
    case currentScope
    case unfiled
    case collection(UUID)

    init(stored: String?) {
        if stored == "unfiled" { self = .unfiled }
        else if let stored, let id = UUID(uuidString: stored) { self = .collection(id) }
        else { self = .currentScope }
    }

    var stored: String? {
        switch self {
        case .currentScope: nil
        case .unfiled: "unfiled"
        case .collection(let id): id.uuidString
        }
    }

    func target(current: UUID?) -> UUID? {
        switch self {
        case .currentScope: current
        case .unfiled: nil
        case .collection(let id): id
        }
    }
}

struct ComposerCollectionContext: View {
    let collections: [Collection]
    let selectedID: UUID?
    let onSelect: (UUID?) -> Void

    private var selected: Collection? { collections.first { $0.id == selectedID } }
    private var parent: Collection? {
        guard let selected else { return nil }
        if let parentID = selected.parentId {
            return collections.first { $0.id == parentID }
        }
        return selected
    }

    var body: some View {
        let children = parent.map { current in collections.filter { $0.parentId == current.id } } ?? []
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Style.Spacing.x3) {
                parentMenu
                if let parent, !children.isEmpty { childMenu(parent: parent, children: children) }
            }
            VStack(alignment: .leading, spacing: 0) {
                parentMenu
                if let parent, !children.isEmpty { childMenu(parent: parent, children: children) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(Style.Color.separator).frame(height: 1)
        }
    }

    private var parentMenu: some View {
        Menu {
            Button("No collection") { onSelect(nil) }
            ForEach(collections.filter { $0.parentId == nil }) { item in
                Button(item.name) { onSelect(item.id) }
            }
        } label: {
            label(parent?.name.collectionDisplayName ?? "Add to collection", icon: "folder")
        }
        .accessibilityLabel("Collection")
        .accessibilityValue(parent?.name ?? "No collection")
    }

    private func childMenu(parent: Collection, children: [Collection]) -> some View {
        Menu {
            Button("No sub-collection") { onSelect(parent.id) }
            ForEach(children) { item in
                Button(item.name) { onSelect(item.id) }
            }
        } label: {
            label(selected?.parentId == nil ? "Sub-collection" : selected?.name.collectionDisplayName ?? "Sub-collection")
        }
        .accessibilityLabel("Sub-collection")
        .accessibilityValue(selected?.parentId == nil ? "None" : selected?.name ?? "None")
    }

    private func label(_ text: String, icon: String? = nil) -> some View {
        HStack(spacing: Style.Spacing.x2) {
            if let icon { Image(systemName: icon) }
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
        }
        .font(Style.Typography.meta())
        .foregroundStyle(Style.Color.secondary)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

nonisolated enum ComposerReplyDraft {
    static func key(owner: UUID, parent: UUID) -> String {
        "composer.draft.reply.\(owner.uuidString).\(parent.uuidString)"
    }

    static func clear(owner: String, defaults: UserDefaults = .standard) {
        let prefix = "composer.draft.reply." + owner + "."
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }

    static func read(key: String?, defaults: UserDefaults = .standard) -> String {
        key.flatMap { defaults.string(forKey: $0) } ?? ""
    }

    static func save(_ content: String, key: String?, defaults: UserDefaults = .standard) {
        guard let key else { return }
        if content.isEmpty { defaults.removeObject(forKey: key) }
        else { defaults.set(content, forKey: key) }
    }
}

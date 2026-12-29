import Foundation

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

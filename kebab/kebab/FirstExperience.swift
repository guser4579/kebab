import Foundation

/// Only two irreversible, installation-local facts. No content or login timestamps.
nonisolated struct FirstExperience {
    let owner: UUID
    var defaults: UserDefaults = .standard
    private var captureKey: String { "first.capture." + owner.uuidString }
    private var identityKey: String { "first.identity." + owner.uuidString }
    var hasKeptEntry: Bool { defaults.bool(forKey: captureKey) }
    var identityRetired: Bool { defaults.bool(forKey: identityKey) }

    func keptEntry() { if !hasKeptEntry { defaults.set(true, forKey: captureKey) } }
    func retireIdentity() { if !identityRetired { defaults.set(true, forKey: identityKey) } }
    func remove() {
        defaults.removeObject(forKey: captureKey)
        defaults.removeObject(forKey: identityKey)
    }

    // GoTrue stamps confirmation and first sign-in separately in the same OTP
    // exchange. Only accept that pair on explicit verification, never restore.
    func isFirstConfirmation(confirmed: Date?, signedIn: Date?) -> Bool {
        guard !hasKeptEntry, let confirmed, let signedIn else { return false }
        return (0..<1).contains(signedIn.timeIntervalSince(confirmed))
    }

    func canOfferName(confirmed: Bool, name: String?, hasShared: Bool) -> Bool {
        confirmed && !identityRetired && !hasShared &&
            (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func hasEditableWork() -> Bool {
        let id = owner.uuidString
        return defaults.dictionaryRepresentation().contains { key, value in
            guard key == "composer.draft.feed." + id || key == "composer.draft.feed.link." + id ||
                    key.hasPrefix("composer.draft.reply." + id + ".") ||
                    key.hasPrefix("composer.edit." + id + ".") else { return false }
            if let text = value as? String { return !text.isEmpty }
            if let data = value as? Data { return !data.isEmpty }
            return true
        }
    }
}

nonisolated enum InvitationMethod: Hashable {
    case email, link
}

/// Eligibility is evaluated only after the user chooses a delivery method.
/// No state transition in this value can create, send or copy an invitation.
nonisolated struct InvitationContinuation: Equatable {
    enum Step: Hashable { case menu, identity(InvitationMethod), email, confirmCopy }
    var step = Step.menu
    var email = ""

    mutating func choose(_ method: InvitationMethod, offer: Bool) {
        step = offer ? .identity(method) : (method == .email ? .email : .confirmCopy)
    }

    mutating func resume() {
        guard case let .identity(method) = step else { return }
        choose(method, offer: false)
    }
}

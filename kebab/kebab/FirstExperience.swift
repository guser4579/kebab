import Foundation

/// Account-scoped drafts still matter for voluntary sign-out.
nonisolated struct FirstExperience {
    let owner: UUID
    var defaults: UserDefaults = .standard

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

/// Only a successful profile read can construct a snapshot. The rendered
/// member label and thumbnail loading state never enter this decision.
nonisolated struct InvitationProfile: Equatable {
    let name: String?
    let avatar: String?

    init(name: String?, avatar: String?) {
        self.name = Self.cleaned(name)
        self.avatar = Self.cleaned(avatar)
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let clean = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !clean.isEmpty else { return nil }
        return clean
    }

    var isIncomplete: Bool { name == nil || avatar == nil }

    // Clearing a saved field is an explicit action in Edit profile.
    func nameToSave(_ input: String) -> String? { Self.cleaned(input) ?? name }

    func canSave(_ input: String, addingPhoto: Bool) -> Bool {
        addingPhoto || nameToSave(input) != name
    }
}

/// Only an explicit method selection starts an attempt. Neither resuming an
/// interrupted attempt nor changing the editor can ever request direct copy.
nonisolated struct InvitationContinuation: Equatable {
    enum Step: Hashable { case menu, identity(InvitationMethod), email, confirmCopy }
    private(set) var step = Step.menu
    private(set) var offeredProfile: InvitationProfile?
    var email = ""

    mutating func choose(_ method: InvitationMethod, profile: InvitationProfile?) -> Bool {
        guard step == .menu else { return false }
        if let profile, profile.isIncomplete {
            offeredProfile = profile
            step = .identity(method)
        } else {
            step = method == .email ? .email : .confirmCopy
            return method == .link
        }
        return false
    }

    mutating func resume() {
        guard case let .identity(method) = step else { return }
        offeredProfile = nil
        step = method == .email ? .email : .confirmCopy
    }

    mutating func back() {
        offeredProfile = nil
        step = .menu
    }
}

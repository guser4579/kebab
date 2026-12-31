import SwiftUI

nonisolated struct EntryIdentity: Codable, Equatable, Sendable {
    nonisolated struct Person: Codable, Equatable, Sendable {
        let name: String
        var avatar_path: String? = nil
        var person_id: UUID? = nil
        var avatar_revision: Int? = nil

        var avatarSource: ProfileAvatarSource {
            .init(path: avatar_path, revision: avatar_revision)
        }

        var initials: String {
            let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            let letters = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
            return letters.isEmpty ? "?" : String(letters.prefix(2))
        }
    }

    let author: Person
    let sharer: Person?

    var accessibilityName: String {
        if let sharer { return "By \(author.name), shared by \(sharer.name)" }
        return "By \(author.name)"
    }
}

nonisolated struct ProfileAvatarSource: Equatable, Sendable {
    let path: String?
    let revision: Int?

    func preferring(_ incoming: Self) -> Self {
        switch (revision, incoming.revision) {
        case let (old?, new?) where old != new:
            return new > old ? incoming : self
        case (_?, nil):
            return self
        case (nil, _?):
            return incoming
        default:
            // The scoped projection returns a storage key even when the
            // profile row still holds its legacy URL at the same revision.
            if let path, !path.contains("://"), incoming.path?.contains("://") == true { return self }
            return incoming.path != nil ? incoming : self
        }
    }
}

@Observable
final class ProfileAvatarRegistry {
    private var sources: [UUID: ProfileAvatarSource] = [:]

    func source(for person: EntryIdentity.Person) -> ProfileAvatarSource {
        guard let id = person.person_id, let known = sources[id] else { return person.avatarSource }
        return known.preferring(person.avatarSource)
    }

    func observe(_ person: EntryIdentity.Person) {
        guard let id = person.person_id else { return }
        let current = source(for: person)
        if sources[id] != current { sources[id] = current }
    }
}

struct OwnEntryProfile: Equatable {
    let userID: UUID
    let person: EntryIdentity.Person
}

extension EnvironmentValues {
    @Entry var ownEntryProfile: OwnEntryProfile?
    @Entry var profileAvatars: ProfileAvatarRegistry?
}

private struct ResolvedEntryIdentity: DynamicProperty {
    let entry: Entry
    @Environment(\.ownEntryProfile) private var ownProfile

    var value: EntryIdentity? {
        let identity = entry.identity
        guard let ownProfile, ownProfile.userID == entry.user_id else { return identity }
        var author = identity?.author ?? ownProfile.person
        let avatar = author.avatarSource.preferring(ownProfile.person.avatarSource)
        author.avatar_path = avatar.path
        author.avatar_revision = avatar.revision
        author.person_id = ownProfile.userID
        return EntryIdentity(author: author, sharer: identity?.sharer)
    }
}

struct EntryProfileRail<Content: View>: View {
    private let identity: ResolvedEntryIdentity
    private let threadNode: UUID?
    private let unread: Bool
    private var dimensions = ProfileRailDimensions()
    @ViewBuilder let content: (EntryCardInsets) -> Content

    init(entry: Entry, inThread: Bool = false, unread: Bool = false, @ViewBuilder content: @escaping (EntryCardInsets) -> Content) {
        identity = ResolvedEntryIdentity(entry: entry)
        threadNode = inThread ? entry.id : nil
        self.unread = unread
        self.content = content
    }

    var body: some View {
        let people = identity.value
        let insets = EntryCardInsets(bodyLeading: dimensions.bodyLeadingInset)
        EntryBodyLayout(insets: insets) {
            IdentityAvatar(person: people?.author, diameter: dimensions.avatarDiameter)
                .overlay(alignment: .topTrailing) {
                    if unread {
                        ActivityUnreadDot(isUnread: true)
                            .padding(2)
                            .background(Style.Color.background, in: Circle())
                    }
                }
                .anchorPreference(key: ThreadAvatarAnchors.self, value: .bounds) { anchor in
                    guard let threadNode else { return [:] }
                    return [threadNode: anchor]
                }
            content(insets)
        }
    }
}

private struct ProfileRailDimensions: DynamicProperty {
    @ScaledMetric(relativeTo: .subheadline) private var diameter: CGFloat = 40

    var avatarDiameter: CGFloat { min(diameter, 52) }
    var bodyLeadingInset: CGFloat {
        Style.Layout.entryContentPadding + avatarDiameter + Style.Spacing.x3
    }
}

struct EntryCardInsets {
    let bodyLeading: CGFloat
    let bodyTrailing = Style.Layout.entryContentPadding

    // Use the same optical column in ancestor rows where the action is hidden.
    var galleryTrailing: CGFloat { bodyTrailing + EntryMoreGlyph.opticalTrailingInset }
}

struct EntryMoreGlyph: View {
    private static let glyphSize = Style.Icon.glyphSmall
    private static let gridSize = Style.Icon.grid

    static var opticalTrailingInset: CGFloat {
        // ellipsis.svg paints through x=21 in a 24-unit viewBox.
        (gridSize - glyphSize) / 2 + glyphSize * (3.0 / 24.0)
    }

    var body: some View {
        Icon("ellipsis", glyphSize: Self.glyphSize, gridSize: Self.gridSize)
            .foregroundColor(Style.Color.secondary)
    }
}

/// Measures the avatar and column once per row. Photos are given the row's
/// width directly, including the width occupied by the avatar and side insets.
struct EntryFullWidthMedia: LayoutValueKey {
    static let defaultValue = false
}

private struct EntryBodyLayout: Layout {
    let insets: EntryCardInsets

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let avatar = subviews[0].sizeThatFits(.unspecified)
        let rows = subviews.dropFirst()
        let width = proposal.width ?? (insets.bodyLeading + insets.bodyTrailing + (rows.map {
            $0.sizeThatFits(.unspecified).width
        }.max() ?? 0))
        let height = rows.reduce(CGFloat.zero) { height, row in
            height + row.sizeThatFits(rowProposal(row, width: width)).height
        }
        return CGSize(width: width, height: max(avatar.height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let avatar = subviews[0].sizeThatFits(.unspecified)
        subviews[0].place(at: CGPoint(x: bounds.minX + insets.bodyTrailing, y: bounds.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(avatar))
        var y = bounds.minY
        for row in subviews.dropFirst() {
            let proposed = rowProposal(row, width: bounds.width)
            let x = row[EntryFullWidthMedia.self] ? bounds.minX : bounds.minX + insets.bodyLeading
            row.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: proposed)
            y += row.sizeThatFits(proposed).height
        }
    }

    private func rowProposal(_ row: LayoutSubview, width: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: row[EntryFullWidthMedia.self] ? width : max(0, width - insets.bodyLeading - insets.bodyTrailing),
                         height: nil)
    }
}

struct ProfileRail<Content: View>: View {
    let person: EntryIdentity.Person?
    var alignment: VerticalAlignment = .top
    var symbol: String? = nil
    var underParentText = false
    @ViewBuilder let content: () -> Content
    private var dimensions = ProfileRailDimensions()

    var body: some View {
        HStack(alignment: alignment, spacing: Style.Spacing.x3) {
            if let symbol {
                Icon(symbol)
                    .foregroundStyle(Style.Color.secondary)
                    .frame(width: dimensions.avatarDiameter, height: dimensions.avatarDiameter)
                    .accessibilityHidden(true)
            } else {
                IdentityAvatar(person: person, diameter: dimensions.avatarDiameter)
            }
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, underParentText ? dimensions.avatarDiameter + Style.Spacing.x3 : 0)
    }
}

struct EntryIdentityHeader: View {
    private let identity: ResolvedEntryIdentity
    var relativeTime: Bool
    var unread: Bool

    init(entry: Entry, relativeTime: Bool = false, unread: Bool = false) {
        identity = ResolvedEntryIdentity(entry: entry)
        self.relativeTime = relativeTime
        self.unread = unread
    }

    var body: some View {
        if relativeTime {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                line(at: Style.Timestamp.relative(for: identity.entry.created_at, relativeTo: context.date))
            }
        } else {
            line(at: Style.Timestamp.absolute(for: identity.entry.created_at))
        }
    }

    private func line(at time: String) -> some View {
        let people = identity.value
        return IdentityMetadata(person: people?.author, metadata: time)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(people.map { "By \($0.author.name)" } ?? "Loading author"), \(time)")
            .accessibilityValue(unread ? "Unread reply" : "")
            .accessibilityIdentifier("entry-identity")
    }
}

struct IdentityMetadata: View {
    let person: EntryIdentity.Person?
    let metadata: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize && !metadata.isEmpty {
            stacked
        } else if typeSize > .large && !metadata.isEmpty {
            ViewThatFits(in: .horizontal) {
                inline.fixedSize(horizontal: true, vertical: false)
                stacked
            }
        } else {
            inline
        }
    }

    private var inline: some View {
        HStack(alignment: .center, spacing: Style.Spacing.x2) {
            name
            time.layoutPriority(1)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.base) {
            name
            time
        }
    }

    private var name: some View {
        Text(person?.name ?? "Author")
            .font(Style.Typography.body().weight(.semibold))
            .foregroundStyle(Style.Color.primaryText)
            .opacity(person == nil ? 0 : 1)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
            .truncationMode(.tail)
            .overlay(alignment: .leading) {
                if person == nil {
                    Capsule().fill(Style.Color.secondary.opacity(0.16))
                        .frame(maxWidth: 60)
                        .frame(height: 9)
                        .accessibilityHidden(true)
                }
            }
    }

    private var time: some View {
        Text(metadata)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
    }
}

struct EntryReminderMetadata: View {
    let reminder: EntryReminder?
    var canDeliver = true
    var onTap: (() -> Void)?

    var body: some View {
        if let reminder {
            switch reminder.lifecycle() {
            case .scheduled:
                ReminderAffordanceView(reminder: reminder, canDeliver: canDeliver, onTap: onTap)
            case .firedUnread:
                ReminderUnreadDot().frame(height: Style.Icon.grid, alignment: .leading)
            case .opened:
                EmptyView()
            }
        }
    }
}

struct IdentityAvatar: View {
    let person: EntryIdentity.Person?
    let diameter: CGFloat
    @Environment(\.supabase) private var client
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.profileAvatars) private var registry
    @State private var result: (key: URL, value: JournalImageObject.LoadResult)?

    var body: some View {
        let source = person.map { registry?.source(for: $0) ?? $0.avatarSource }
        let object = source?.path.flatMap { path in
            client.flatMap { AttachmentStorage(supabase: $0).profileAvatarObject(path) }
        }
        let cached = object.flatMap { ImageCache.shared.object(forKey: $0.cacheURL as NSURL) }
        let outcome = object?.cacheURL == result?.key ? result?.value : nil
        let missing: Bool = if case .missing? = outcome { true } else { false }
        let loading = person == nil || (object != nil && !missing)

        ZStack {
            Circle().fill(Style.Color.composerBackground)
            if let image = cached ?? outcome?.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if loading {
                Circle().fill(Style.Color.secondary.opacity(0.10))
            } else if let person {
                Text(person.initials)
                    .font(Style.Typography.face(min(13, diameter / 2), .medium))
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, min(5, diameter * 0.12))
                    .foregroundStyle(Style.Color.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: person) {
            if let person { registry?.observe(person) }
        }
        .task(id: scenePhase == .active ? object?.cacheURL : nil) {
            guard scenePhase == .active, let object, let client else { return }
            var delay: Int64 = 2
            while !Task.isCancelled {
                let value = await object.loadAvatar(using: client)
                guard !Task.isCancelled else { return }
                result = (object.cacheURL, value)
                guard case .retryable = value else { return }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                delay = min(delay * 2, 30)
            }
        }
    }
}

import SwiftUI

nonisolated struct EntryIdentity: Codable, Equatable, Sendable {
    nonisolated struct Person: Codable, Equatable, Sendable {
        let name: String
        var avatar_path: String? = nil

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

struct OwnEntryProfile: Equatable {
    let userID: UUID
    let person: EntryIdentity.Person
}

extension EnvironmentValues {
    @Entry var ownEntryProfile: OwnEntryProfile?
}

private struct ResolvedEntryIdentity: DynamicProperty {
    let entry: Entry
    @Environment(\.ownEntryProfile) private var ownProfile

    var value: EntryIdentity? {
        if let identity = entry.identity { return identity }
        if let ownProfile, ownProfile.userID == entry.user_id {
            return EntryIdentity(author: ownProfile.person, sharer: nil)
        }
        return nil
    }
}

struct EntryProfileRail<Content: View>: View {
    private let identity: ResolvedEntryIdentity
    @ViewBuilder let content: () -> Content

    init(entry: Entry, @ViewBuilder content: @escaping () -> Content) {
        identity = ResolvedEntryIdentity(entry: entry)
        self.content = content
    }

    var body: some View {
        let people = identity.value
        VStack(alignment: .leading, spacing: Style.Spacing.x2) {
            if let sharer = people?.sharer {
                ProfileRail(person: sharer, alignment: .center) {
                    Text("Shared by \(sharer.name)")
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.secondary)
                        .lineLimit(1)
                }
                .accessibilityHidden(true)
            }

            ProfileRail(person: people?.author, content: content)
        }
    }
}

struct ProfileRail<Content: View>: View {
    let person: EntryIdentity.Person?
    var alignment: VerticalAlignment = .top
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: alignment, spacing: Style.Spacing.x3) {
            IdentityAvatar(person: person)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct EntryIdentityHeader: View {
    private let identity: ResolvedEntryIdentity
    var relativeTime: Bool

    init(entry: Entry, relativeTime: Bool = false) {
        identity = ResolvedEntryIdentity(entry: entry)
        self.relativeTime = relativeTime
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
            .accessibilityLabel("\(people?.accessibilityName ?? "Loading author"), \(time)")
            .accessibilityIdentifier("entry-identity")
    }
}

struct IdentityMetadata: View {
    let person: EntryIdentity.Person?
    let metadata: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Keep the name's line metrics while its contents are unavailable.
            Text(person?.name ?? "Author")
                .font(Style.Typography.face(14, .medium))
                .foregroundStyle(Style.Color.primaryText)
                .opacity(person == nil ? 0 : 1)
                .lineLimit(1)
                .overlay(alignment: .leading) {
                    if person == nil {
                        Capsule().fill(Style.Color.secondary.opacity(0.16))
                            .frame(width: 62, height: 9)
                            .accessibilityHidden(true)
                    }
                }
            Text(metadata)
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
                .lineLimit(1)
        }
    }
}

private struct IdentityAvatar: View {
    let person: EntryIdentity.Person?
    @Environment(\.supabase) private var client
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .subheadline) private var diameter = 36.0
    @State private var result: (key: URL, image: UIImage?)?

    var body: some View {
        let object = person?.avatar_path.flatMap { path in
            client.flatMap { AttachmentStorage(supabase: $0).profileAvatarObject(path) }
        }
        let cached = object.flatMap { ImageCache.shared.object(forKey: $0.cacheURL as NSURL) }
        let matchingResult = object?.cacheURL == result?.key ? result : nil
        let loading = person == nil || (object != nil && cached == nil && matchingResult == nil)

        ZStack {
            Circle().fill(Style.Color.composerBackground)
            if let image = cached ?? matchingResult?.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if loading {
                Circle().fill(Style.Color.secondary.opacity(0.10))
            } else if let person {
                Text(person.initials)
                    .font(Style.Typography.face(13, .medium))
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 5)
                    .foregroundStyle(Style.Color.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: min(diameter, 48), height: min(diameter, 48))
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: scenePhase == .active ? object?.cacheURL : nil) {
            guard scenePhase == .active, let object, let client else { return }
            let image = await object.load(using: client, profileAvatar: true)
            guard !Task.isCancelled else { return }
            result = (object.cacheURL, image)
        }
    }
}

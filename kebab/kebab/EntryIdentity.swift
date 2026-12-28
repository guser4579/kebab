import SwiftUI

nonisolated struct EntryIdentity: Decodable, Equatable {
    nonisolated struct Person: Decodable, Equatable {
        let name: String
        var avatar_path: String? = nil
    }

    let author: Person
    let sharer: Person?

    var accessibilityName: String {
        if let sharer { return "By \(author.name), shared by \(sharer.name)" }
        return "By \(author.name)"
    }
}

struct EntryIdentityHeader: View {
    let entry: Entry
    let repository: MultiplayerRepository?
    var relativeTime = false
    @State private var identity: EntryIdentity?

    var body: some View {
        Group {
            if relativeTime {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    line(at: Style.Timestamp.relative(for: entry.created_at, relativeTo: context.date))
                }
            } else {
                line(at: Style.Timestamp.absolute(for: entry.created_at))
            }
        }
        .task(id: "\(entry.id)-\(entry.revision)") {
            let result = try? await repository?.entryIdentity(entry.id)
            if !Task.isCancelled { identity = result }
        }
    }

    private func line(at time: String) -> some View {
        let availableIdentity = identity ?? EntryIdentity(author: .init(name: "Member"), sharer: nil)
        return IdentityLine(person: availableIdentity.author, metadata: time, repository: repository,
                            sharer: availableIdentity.sharer?.name)
            .accessibilityLabel("\(availableIdentity.accessibilityName), \(time)")
            .accessibilityIdentifier("entry-identity")
    }
}

struct IdentityLine: View {
    let person: EntryIdentity.Person
    let metadata: String
    let repository: MultiplayerRepository?
    var sharer: String?

    var body: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            IdentityAvatar(path: person.avatar_path, repository: repository)

            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Style.Spacing.x2) {
                        name.fixedSize(horizontal: true, vertical: false)
                        time.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        time
                    }
                }

                if let sharer {
                    Text("Shared by \(sharer)")
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.secondary)
                }
            }
            .frame(minHeight: Style.Icon.grid, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(person.name)
            .font(Style.Typography.face(13, .medium))
            .foregroundStyle(Style.Color.primaryText)
            .lineLimit(1)
    }

    private var time: some View {
        Text(metadata)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
    }
}

private struct IdentityAvatar: View {
    let path: String?
    let repository: MultiplayerRepository?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Circle().fill(Style.Color.composerBackground)
                    .overlay {
                        Icon("user-square", glyphSize: Style.Icon.glyphSmall)
                            .foregroundStyle(Style.Color.secondary)
                    }
            }
        }
        .frame(width: Style.Icon.grid, height: Style.Icon.grid)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: path) {
            image = nil
            guard let path, let data = try? await repository?.avatarBytes(path: path), !Task.isCancelled else { return }
            image = UIImage(data: data)
        }
    }
}

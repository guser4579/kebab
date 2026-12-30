//
//  DetailHeaderBar.swift
//  kebab
//

import SwiftUI

/// The pushed-screen header: a centred title with the back chevron on the
/// leading edge, closed by the 1pt rule. Shared by Entry and the Explore lens
/// lists so they stay identical.
struct DetailHeaderBar<Context: View>: View {

    let title: String
    let onBack: () -> Void
    var context: Context?

    init(title: String, onBack: @escaping () -> Void) where Context == EmptyView {
        self.title = title
        self.onBack = onBack
    }

    init(onBack: @escaping () -> Void, @ViewBuilder context: () -> Context) {
        self.title = ""
        self.onBack = onBack
        self.context = context()
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            if let context {
                HStack(alignment: .center, spacing: Style.Spacing.x4) {
                    backButton
                    context
                }
                .padding(.horizontal, Style.Spacing.x4)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                topBar
            }

            Color.clear
                .frame(height: 12)

            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .background(Style.Color.background)
    }

    private var topBar: some View {
        ZStack {
            Text(title)
                .font(Style.Typography.face(16, .medium))
                .foregroundColor(Style.Color.primaryText)

            HStack {
                backButton

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Style.Spacing.x4)
            .frame(height: 24, alignment: .center)
        }
        .frame(height: 24)
    }

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(Style.Color.secondary)
                .frame(width: 24, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}

struct SharedEntryDetailHeader: View {
    let entry: Entry
    let repository: MultiplayerRepository
    let onBack: () -> Void
    @Environment(\.partialSheets) private var partialSheets
    @Environment(\.sharedPeopleRevision) private var peopleRevision
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = 128
    @State private var people: [EntryIdentity.Person]?
    @State private var collaborationWidth = 0

    private let avatarDiameter: CGFloat = 22
    private let avatarOverlap: CGFloat = 4

    private struct LoadKey: Equatable {
        let entryID: UUID
        let revision: Int
        let active: Bool
    }

    private var title: String {
        entry.identity.map { "\($0.author.name)’s shared entry" } ?? "Shared entry"
    }

    private var subtitle: String? {
        people.map { $0.count == 1 ? "1 person in this entry" : "\($0.count) people in this entry" }
    }

    var body: some View {
        DetailHeaderBar(onBack: onBack) {
            HStack(alignment: .center, spacing: Style.Spacing.x3) {
                Button(action: showPeople) {
                    HStack(alignment: .center, spacing: Style.Spacing.x2) {
                        if let people, let visible = avatarCount(total: people.count) {
                            avatarStack(people, visible: visible)
                        }
                        VStack(alignment: .leading, spacing: Style.Spacing.base) {
                            entryTitle
                            if let subtitle {
                                Text(subtitle)
                                    .font(Style.Typography.meta())
                                    .foregroundStyle(Style.Color.secondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
                .accessibilityLabel([title, subtitle].compactMap { $0 }.joined(separator: ", "))
                .accessibilityHint("Shows people in this entry")
                .accessibilityIdentifier("shared-entry-people")
                .onGeometryChange(for: Int.self) { Int($0.size.width.rounded(.down)) } action: {
                    collaborationWidth = $0
                }
                Text("SHARED")
                    .font(Style.Typography.meta().weight(.semibold))
                    .foregroundStyle(Style.Color.linkAccent)
                    .padding(.horizontal, Style.Spacing.x2)
                    .padding(.vertical, Style.Spacing.base)
                    .background(Style.Color.linkAccent.opacity(0.12), in: Capsule())
                    .fixedSize()
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityIdentifier("shared-entry-status")
            }
        }
        .task(id: LoadKey(entryID: entry.id, revision: peopleRevision, active: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            do {
                let current = try await repository.participants(for: entry.id)
                if !Task.isCancelled { people = current }
            } catch {
                if !Task.isCancelled { people = nil }
            }
        }
    }

    private var entryTitle: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize, let author = entry.identity?.author.name {
                Text("\(author)’s")
                    .lineLimit(2)
                Text("shared entry")
                    .lineLimit(2)
            } else {
                Text(title)
                    .lineLimit(3)
                    .truncationMode(.middle)
            }
        }
        .font(Style.Typography.body().weight(.semibold))
        .foregroundStyle(Style.Color.primaryText)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func avatarCount(total: Int) -> Int? {
        guard total > 0 else { return nil }
        // Use the width offered between Back and the status pill. Keep space
        // for the text before choosing how much of the roster to preview.
        let textWidth = min(readingWidth, 156)
        let available = CGFloat(collaborationWidth) - textWidth - Style.Spacing.x2
        return (1...min(3, total)).reversed().first { visible in
            let remaining = total - visible
            let overlaps = remaining > 0 ? visible : visible - 1
            return CGFloat(visible) * avatarDiameter + overflowWidth(remaining)
                - CGFloat(overlaps) * avatarOverlap <= available
        }
    }

    private func overflowWidth(_ remaining: Int) -> CGFloat {
        guard remaining > 0 else { return 0 }
        let glyphs = String(remaining).count + 1
        return max(avatarDiameter, CGFloat(glyphs) * 7 + Style.Spacing.x2)
    }

    private func avatarStack(_ people: [EntryIdentity.Person], visible: Int) -> some View {
        let remaining = people.count - visible
        return HStack(spacing: -avatarOverlap) {
            ForEach(Array(people.prefix(visible).enumerated()), id: \.offset) { _, person in
                IdentityAvatar(person: person, diameter: avatarDiameter)
                    .overlay { Circle().strokeBorder(Style.Color.background, lineWidth: 1) }
            }
            if remaining > 0 {
                Text("+\(remaining)")
                    .font(Style.Typography.face(11, .medium))
                    .foregroundStyle(Style.Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: overflowWidth(remaining), height: avatarDiameter)
                    .background(Style.Color.composerBackground, in: Capsule())
            }
        }
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }

    private func showPeople() {
        partialSheets?.present { actions in
            SharedEntryPeopleSheet(entryID: entry.id, repository: repository, dismiss: { actions.dismiss() })
        }
    }
}

private struct SharedEntryPeopleSheet: View {
    let entryID: UUID
    let repository: MultiplayerRepository
    let dismiss: () -> Void
    @Environment(\.sharedPeopleRevision) private var peopleRevision
    @State private var people: [EntryIdentity.Person]?
    @State private var failed = false
    @State private var reload = 0

    var body: some View {
        EntryPartialSheet(onDismiss: dismiss) {
            VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                Text("People in this entry")
                    .font(Style.Typography.meta().weight(.semibold))
                    .foregroundStyle(Style.Color.secondary)
                    .accessibilityAddTraits(.isHeader)
                if let people {
                    ForEach(Array(people.enumerated()), id: \.offset) { _, person in
                        ProfileRail(person: person, alignment: .center) {
                            Text(person.name).font(Style.Typography.body())
                        }
                    }
                } else if failed {
                    Button("Retry loading people") { reload &+= 1 }.frame(minHeight: 44)
                } else {
                    ProgressView("Loading people")
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x3)
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            .accessibilityIdentifier("shared-entry-people-sheet")
        }
        .task(id: [peopleRevision, reload]) {
            people = nil
            failed = false
            do {
                let current = try await repository.participants(for: entryID)
                guard !Task.isCancelled else { return }
                if let current { people = current } else { dismiss() }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

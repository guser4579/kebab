//
//  DetailHeaderBar.swift
//  kebab
//

import SwiftUI

struct ArchiveRandomControl: View {
    let isPreparing: Bool
    let canAdvance: Bool
    let advance: () -> Void
    // The supplied SVG ends 2 units inside its 24-unit view box.
    static let opticalInset = Style.Icon.glyphSmall * 2 / 24

    var body: some View {
        Button(action: advance) {
            Group {
                if isPreparing { ProgressView().controlSize(.small) }
                else { Icon("shuffle", glyphSize: Style.Icon.glyphSmall, gridSize: Style.Icon.glyphSmall) }
            }
            .foregroundStyle(Style.Color.primaryText)
            .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPreparing || !canAdvance)
        .accessibilityLabel("Next random entry")
        .accessibilityIdentifier("next-random-entry")
    }
}

/// The pushed-screen header: a centred title with the back chevron on the
/// leading edge, closed by the 1pt rule. Shared by Entry and the Explore lens
/// lists so they stay identical.
struct DetailHeaderBar<Context: View>: View {

    let title: String
    let onBack: () -> Void
    var context: Context?
    var randomControl: ArchiveRandomControl?

    init(title: String, onBack: @escaping () -> Void,
         randomControl: ArchiveRandomControl? = nil) where Context == EmptyView {
        self.title = title
        self.onBack = onBack
        self.randomControl = randomControl
    }

    init(onBack: @escaping () -> Void, randomControl: ArchiveRandomControl? = nil,
         @ViewBuilder context: () -> Context) {
        self.title = ""
        self.onBack = onBack
        self.context = context()
        self.randomControl = randomControl
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: Style.Layout.pageHeaderTopOffset)

            if let context {
                HStack(alignment: .center, spacing: Style.Spacing.x4) {
                    BackChevronButton(action: onBack)
                    context
                    if let randomControl { randomControl }
                }
                .padding(.leading, Style.Spacing.x4)
                .padding(.trailing, trailingGutter)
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
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Style.Icon.actionHit + Style.Spacing.x2)

            HStack {
                BackChevronButton(action: onBack)

                Spacer(minLength: 0)
                if let randomControl { randomControl }
            }
            .padding(.leading, Style.Spacing.x4)
            .padding(.trailing, trailingGutter)
            .frame(height: Style.Layout.pageHeaderRowHeight, alignment: .center)
        }
        .frame(minHeight: Style.Layout.pageHeaderRowHeight)
    }

    private var trailingGutter: CGFloat {
        Style.Spacing.x4 - (randomControl == nil ? 0 : ArchiveRandomControl.opticalInset)
    }
}

struct SharedEntryDetailHeader: View {
    let entry: Entry
    let repository: MultiplayerRepository
    let onBack: () -> Void
    var randomControl: ArchiveRandomControl?
    @Environment(\.partialSheets) private var partialSheets
    @Environment(\.sharedPeopleRevision) private var peopleRevision
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var readingWidth: CGFloat = 128
    @State private var people: [EntryIdentity.Person]?
    @State private var collaborationWidth = 0

    private let avatarDiameter: CGFloat = 32
    private let avatarOverlap: CGFloat = 12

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
        DetailHeaderBar(onBack: onBack, randomControl: randomControl) {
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
                .frame(maxWidth: .infinity, minHeight: Style.Icon.actionHit, alignment: .leading)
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
            }
        }
        .font(Style.Typography.body().weight(.semibold))
        .foregroundStyle(Style.Color.primaryText)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func avatarCount(total: Int) -> Int? {
        guard total > 0 else { return nil }
        // Use the width offered beside Back. Keep space
        // for the text before choosing how much of the roster to preview.
        let textWidth = min(readingWidth, 156)
        let available = CGFloat(collaborationWidth) - textWidth - Style.Spacing.x2
        return (1...min(2, total)).reversed().first { visible in
            let bubbles = visible < total ? visible + 1 : visible
            let width = avatarDiameter + CGFloat(bubbles - 1) * (avatarDiameter - avatarOverlap)
            return width <= available
        }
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
                    .font(Style.Typography.face(12, .medium))
                    .foregroundStyle(Style.Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 2)
                    .frame(width: avatarDiameter, height: avatarDiameter)
                    .background(Style.Color.composerBackground, in: Circle())
                    .overlay { Circle().strokeBorder(Style.Color.background, lineWidth: 1) }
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
                    ContextualSheetStatus.retry("Retry loading people") { reload &+= 1 }
                } else {
                    ContextualSheetStatus.loading("Loading people")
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

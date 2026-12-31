import SwiftUI

nonisolated struct EmojiCatalog: Sendable {
    struct Item: Decodable, Identifiable, Sendable {
        let id: String
        let name: String
    }

    struct Category: Decodable, Identifiable, Sendable {
        let name: String
        let items: [Item]
        var id: String { name }
    }

    let categories: [Category]
    let names: [String: String]
    private let searchable: [(Item, String)]
    static let quickDefaults = ["❤️", "👍", "😂", "🙌", "🤔", "💡"]

    static let library: EmojiCatalog = {
        let url = Bundle.main.url(forResource: "EmojiCatalog", withExtension: "json")
        let categories = url.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Category].self, from: $0) } ?? []
        return EmojiCatalog(categories: categories)
    }()

    init(categories: [Category]) {
        self.categories = categories
        let items = categories.flatMap(\.items)
        names = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.name) })
        searchable = items.map { ($0, ($0.name + " " + $0.id).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)) }
    }

    func search(_ query: String) -> [Item] {
        let terms = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split(whereSeparator: \.isWhitespace)
        return searchable.filter { _, keys in terms.allSatisfy { keys.contains($0) } }.map(\.0)
    }

    func quick(recent: [String]) -> [String] {
        var seen = Set<String>()
        return Array((recent + Self.quickDefaults).filter { seen.insert($0).inserted }.prefix(6))
    }

    func name(_ emoji: String) -> String { names[emoji] ?? emoji }
}

struct AddEntryReactionButton: View {
    let entry: Entry
    @Environment(\.partialSheets) private var sheets
    @Environment(\.entryReactions) private var store

    var body: some View {
        if let store, let sheets, store.isAvailable(entry) {
            Button {
                guard !sheets.isPresented else { return }
                sheets.present { actions in
                    ReactionPicker(entry: entry, store: store, dismiss: { actions.dismiss() })
                }
            } label: {
                EntryActionGlyph(icon: "reaction-add")
            }
            .entryActionButton()
            .accessibilityLabel(entry.parent_id == nil ? "Add reaction to entry" : "Add reaction to comment")
            .accessibilityIdentifier("add-entry-reaction")
        }
    }
}

struct EntryReactionChips: View {
    let entry: Entry
    var showsActions = true
    @Environment(\.entryReactions) private var store
    @Environment(\.partialSheets) private var sheets
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bucket: ReactionBucket?

    var body: some View {
        let chips = bucket?.chips ?? store?.initialChips(for: entry) ?? []
        VStack(spacing: 0) {
            if let store, store.isAvailable(entry), !chips.isEmpty {
                ReactionFlowLayout {
                    ForEach(chips) { reaction in
                        chip(reaction, store: store)
                            .transition(reduceMotion ? .identity : .opacity)
                    }
                }
                .padding(.vertical, Style.Spacing.reactionGroup)
                .transition(reduceMotion ? .identity : .opacity)
            } else if store?.isAwaitingInitialResult(for: entry) == true {
                Capsule()
                    .fill(Style.Color.elevatedSurface)
                    .frame(width: Style.Icon.actionHit, height: Style.Spacing.x3)
                    .frame(height: Style.Icon.actionHit, alignment: .center)
                    .padding(.vertical, Style.Spacing.reactionGroup)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(bucket?.loading == false ? 0 : 1)
                    .accessibilityHidden(true)
                    .transition(reduceMotion ? .identity : .opacity)
            } else {
                // Keep the subscription mounted after an empty result.
                Color.clear.frame(height: showsActions ? Style.Spacing.replyBelowBody : 0).accessibilityHidden(true)
            }
        }
        .onAppear { updateWatch() }
        .onChange(of: store?.isAvailable(entry) == true) { _, _ in updateWatch() }
        .onDisappear {
            if bucket != nil { store?.unwatch(entry.id); bucket = nil }
        }
    }

    private func updateWatch() {
        if let store, store.isAvailable(entry) {
            if bucket == nil { bucket = store.watch(entry) }
        } else if bucket != nil {
            store?.unwatch(entry.id)
            bucket = nil
        }
    }

    private func chip(_ reaction: EntryReaction, store: EntryReactionStore) -> some View {
        let emojiName = EmojiCatalog.library.name(reaction.emoji)
        return HStack(spacing: Style.Spacing.base) {
            Text(reaction.emoji).font(Style.Typography.meta()).lineLimit(1, reservesSpace: true)
            Text(reaction.count.formatted())
                .font(Style.Typography.meta())
                .monospacedDigit()
                .lineLimit(1, reservesSpace: true)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(Style.Animation.reactionChange(reduceMotion: reduceMotion), value: reaction.count)
        }
        .foregroundStyle(reaction.selected ? Style.Color.linkAccent : Style.Color.secondary)
        .padding(Style.Spacing.reactionPillPadding)
        .background(
            reaction.selected ? Style.Color.linkAccent.opacity(0.1) : Style.Color.elevatedSurface,
            in: Capsule()
        )
        .frame(minWidth: Style.Icon.actionHit, minHeight: Style.Icon.actionHit)
        .contentShape(Rectangle())
        .gesture(
            LongPressGesture().exclusively(before: TapGesture()).onEnded { gesture in
                switch gesture {
                case .first: showPeople(emoji: reaction.emoji, store: store)
                case .second: toggle(reaction.emoji, store: store)
                }
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emojiName)
        .accessibilityValue(reaction.count == 1 ? "1 reaction" : "\(reaction.count) reactions")
        .accessibilityHint(reaction.selected ? "Remove your reaction" : "Add your reaction")
        .accessibilityAddTraits(reaction.selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle(reaction.emoji, store: store) }
        .accessibilityAction(named: Text("Show who reacted")) { showPeople(emoji: reaction.emoji, store: store) }
        .accessibilityIdentifier("entry-reaction-chip")
    }

    private func toggle(_ emoji: String, store: EntryReactionStore) {
        withAnimation(Style.Animation.reactionChange(reduceMotion: reduceMotion)) {
            store.toggle(emoji, for: entry)
        }
    }

    private func showPeople(emoji: String, store: EntryReactionStore) {
        guard let sheets, !sheets.isPresented, store.isAvailable(entry) else { return }
        sheets.present { actions in
            ReactionPeople(entry: entry, emoji: emoji, store: store, dismiss: { actions.dismiss() })
        }
    }
}

private struct ReactionFlowLayout: Layout {
    private let spacing = Style.Spacing.base

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (CGSize, [CGPoint]) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        let positions = subviews.map { item in
            let size = item.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            let origin = CGPoint(x: x, y: y)
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            return origin
        }
        return (CGSize(width: widest, height: y + rowHeight), positions)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).0
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Keep the same line breaks as the sizing pass, including proposal rounding.
        let positions = arrange(subviews, width: proposal.width ?? .infinity).1
        for (subview, point) in zip(subviews, positions) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                          anchor: .topLeading, proposal: .unspecified)
        }
    }
}

private struct ReactionPicker: View {
    let entry: Entry
    let store: EntryReactionStore
    let dismiss: () -> Void
    @State private var browsing = false
    @State private var search = ""
    @State private var category = "Smileys & Emotion"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var glyphSize = 24.0

    private var library: EmojiCatalog { .library }
    private let columns = [GridItem(.adaptive(minimum: 44), spacing: 0)]

    var body: some View {
        EntryPartialSheet(title: browsing ? "Choose emoji" : nil,
                          contentHandlesScrolling: browsing, onDismiss: dismiss) {
            Group {
                if browsing { browser }
                else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) { quickButtons }
                        LazyVGrid(columns: columns, spacing: 0) { quickButtons }
                    }
                }
            }
            .padding(.horizontal, Style.Spacing.x4)
            .padding(.top, Style.Spacing.x2)
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
        }
        .onChange(of: store.isAvailable(entry)) { _, available in if !available { dismiss() } }
    }

    @ViewBuilder private var quickButtons: some View {
        ForEach(library.quick(recent: store.recent), id: \.self) { emoji in
            emojiButton(emoji, name: library.name(emoji))
        }
        Button { browsing = true } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Style.Color.secondary)
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Browse all emoji")
        .accessibilityIdentifier("browse-reaction-emoji")
    }

    private var browser: some View {
        VStack(spacing: Style.Spacing.x2) {
            HStack(spacing: Style.Spacing.x2) {
                Icon("search", glyphSize: Style.Icon.glyphSmall)
                    .accessibilityHidden(true)
                TextField("Search emoji", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("reaction-emoji-search")
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .frame(width: Style.Icon.actionHit, height: Style.Icon.actionHit)
                            .contentShape(Rectangle())
                    }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear emoji search")
                }
            }
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.primaryText)
            .padding(.horizontal, Style.Spacing.x3)
            .frame(minHeight: 44)
            .background(Style.Color.elevatedSurface, in: Capsule())

            if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Menu {
                    ForEach(library.categories) { group in
                        Button {
                            category = group.name
                        } label: {
                            if category == group.name { Label(group.name, systemImage: "checkmark") }
                            else { Text(group.name) }
                        }
                    }
                } label: {
                    HStack {
                        Text(category).font(Style.Typography.meta())
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        Spacer()
                    }
                    .foregroundStyle(Style.Color.secondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Emoji category, \(category)")
            }

            ScrollView {
                let items = search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? library.categories.first { $0.name == category }?.items ?? []
                    : library.search(search)
                if items.isEmpty {
                    Text("No emoji found")
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 0) {
                        ForEach(items) { emojiButton($0.id, name: $0.name) }
                    }
                }
            }
            .id(category)
            .scrollDismissesKeyboard(.interactively)
            .frame(maxHeight: 220)
        }
    }

    private func emojiButton(_ emoji: String, name: String) -> some View {
        Button {
            withAnimation(Style.Animation.reactionChange(reduceMotion: reduceMotion)) {
                store.toggle(emoji, for: entry, addOnly: true)
            }
            dismiss()
        } label: {
            Text(emoji)
                .font(.system(size: min(32, glyphSize)))
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityIdentifier("reaction-emoji-option")
    }
}

private struct ReactionPeople: View {
    let entry: Entry
    let emoji: String
    let store: EntryReactionStore
    let dismiss: () -> Void
    @State private var people: [EntryIdentity.Person]?
    @State private var failed = false
    @State private var reload = 0

    var body: some View {
        EntryPartialSheet(title: "\(emoji) Reactions", onDismiss: dismiss) {
            VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                if let people, people.isEmpty {
                    ContextualSheetStatus.empty("No current reactions")
                } else if let people {
                    ForEach(people.indices, id: \.self) { index in
                        ProfileRail(person: people[index], alignment: .center) {
                            Text(people[index].name).font(Style.Typography.body())
                        }
                    }
                } else if failed {
                    ContextualSheetStatus.retry("Retry loading reactions") { reload += 1 }
                } else {
                    ContextualSheetStatus.loading("Loading reactions")
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x3)
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
        }
        .onChange(of: store.isAvailable(entry)) { _, available in
            if !available { people = nil; dismiss() }
        }
        .task(id: reload) {
            failed = false
            do {
                let fetched = try await store.repository.people(entryID: entry.id, emoji: emoji)
                if !Task.isCancelled, store.isAvailable(entry) { people = fetched }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

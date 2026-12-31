import SwiftUI

struct SearchFiltersSheet: View {
    let collections: [Collection]
    let people: [SearchPerson]
    let onDismiss: () -> Void
    let apply: (SearchFilters) -> Void

    @State private var filters: SearchFilters
    private let calendar = Calendar.current

    init(filters: SearchFilters, collections: [Collection], people: [SearchPerson],
         onDismiss: @escaping () -> Void, apply: @escaping (SearchFilters) -> Void) {
        _filters = State(initialValue: filters)
        self.collections = collections
        self.people = people
        self.onDismiss = onDismiss
        self.apply = apply
    }

    var body: some View {
        EntryPartialSheet(title: "Search filters", contentHandlesScrolling: true, onDismiss: onDismiss) {
            VStack(spacing: Style.Spacing.x2) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        row("Collection") {
                            Picker("Collection", selection: $filters.collectionID) {
                                Text("All").tag(nil as UUID?)
                                ForEach(collections) { collection in
                                    Text(collectionPath(collection)).tag(Optional(collection.id))
                                }
                            }
                            .labelsHidden()
                            .accessibilityLabel("Collection")
                        }
                        selector("Content", selection: $filters.content)
                        selector("Sort", selection: $filters.sort)
                        selector("Results", selection: $filters.object)
                        selector("Access", selection: $filters.audience)
                        if !people.isEmpty {
                            selector("People by", selection: $filters.personRole)
                            row("Person") {
                                Picker("Person", selection: $filters.personID) {
                                    Text("Anyone").tag(nil as UUID?)
                                    ForEach(people) { person in Text(person.name).tag(Optional(person.id)) }
                                }
                                .labelsHidden()
                                .accessibilityLabel("Person")
                            }
                        }
                        selector("Date field", selection: $filters.dateField)
                        dateRow("From", date: $filters.from, exclusiveEnd: false)
                        dateRow("Through", date: $filters.until, exclusiveEnd: true)
                        Button("Reset filters") { filters = SearchFilters() }
                            .font(Style.Typography.body())
                            .foregroundStyle(Style.Color.linkAccent)
                            .frame(minHeight: 44)
                    }
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, Style.Spacing.x2)
                }
                .frame(maxHeight: 428)
                .scrollBounceBehavior(.basedOnSize)

                EntryPartialSheetPrimary(title: "Apply filters",
                                         disabled: filters.from.map { start in filters.until.map { $0 <= start } ?? false } ?? false) {
                    apply(filters)
                }
                .accessibilityIdentifier("apply-search-filters")
            }
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
        }
    }

    private func selector<Option: CaseIterable & RawRepresentable & Hashable>(
        _ title: String, selection: Binding<Option>
    ) -> some View where Option.RawValue == String {
        row(title) {
            Picker(title, selection: selection) {
                ForEach(Array(Option.allCases), id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .labelsHidden()
            .accessibilityLabel(title)
        }
    }

    private func row<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Style.Spacing.x2) { label(title); Spacer(); value() }
            VStack(alignment: .leading, spacing: Style.Spacing.base) { label(title); value() }
        }
        .frame(maxWidth: .infinity, minHeight: Style.Icon.actionHit, alignment: .leading)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.primaryText)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func dateRow(_ title: String, date: Binding<Date?>, exclusiveEnd: Bool) -> some View {
        row(title) {
            if date.wrappedValue != nil {
                HStack {
                    DatePicker(title, selection: Binding(
                        get: {
                            let saved = date.wrappedValue ?? .now
                            return exclusiveEnd ? calendar.date(byAdding: .day, value: -1, to: saved) ?? saved : saved
                        },
                        set: { date.wrappedValue = dateBoundary($0, exclusiveEnd: exclusiveEnd) }
                    ), displayedComponents: .date)
                    .labelsHidden()
                    .accessibilityLabel(title)
                    Button { date.wrappedValue = nil } label: {
                        Icon("close", glyphSize: Style.Icon.glyphSmall)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear \(title.lowercased()) date")
                }
            } else {
                Button("Any date") { date.wrappedValue = dateBoundary(.now, exclusiveEnd: exclusiveEnd) }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Choose \(title.lowercased()) date")
            }
        }
    }

    private func dateBoundary(_ date: Date, exclusiveEnd: Bool) -> Date {
        let day = calendar.startOfDay(for: date)
        return exclusiveEnd ? calendar.date(byAdding: .day, value: 1, to: day) ?? day : day
    }

    private func collectionPath(_ collection: Collection) -> String {
        let parent = collections.first { $0.id == collection.parentId }
        return parent.map { $0.name + " / " + collection.name } ?? collection.name
    }
}

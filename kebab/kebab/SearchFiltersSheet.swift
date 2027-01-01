import SwiftUI

enum SearchFilterFacet: String, CaseIterable, Identifiable {
    case collection, content, results, access, person, date, sort

    var id: Self { self }
    var label: String { rawValue.capitalized }
}

struct SearchFiltersSheet: View {
    let collections: [Collection]
    let people: [SearchPerson]
    let onDismiss: () -> Void
    let apply: (SearchFilters) -> Void
    let initialFacet: SearchFilterFacet?

    @State private var filters: SearchFilters
    private let calendar = Calendar.current

    init(filters: SearchFilters, collections: [Collection], people: [SearchPerson],
         initialFacet: SearchFilterFacet? = nil, onDismiss: @escaping () -> Void, apply: @escaping (SearchFilters) -> Void) {
        _filters = State(initialValue: filters)
        self.collections = collections
        self.people = people
        self.onDismiss = onDismiss
        self.apply = apply
        self.initialFacet = initialFacet
    }

    var body: some View {
        EntryPartialSheet(title: "Search filters", contentHandlesScrolling: true, onDismiss: onDismiss) {
            VStack(spacing: Style.Spacing.x2) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            row("Collection") {
                                optionsMenu("Collection", selection: $filters.collectionID,
                                            choices: [SearchFilterOption(value: nil as UUID?, title: "All")] + collections.map {
                                    SearchFilterOption(value: Optional($0.id), title: collectionPath($0))
                                })
                            }
                            .id(SearchFilterFacet.collection)
                            selector("Content", selection: $filters.content).id(SearchFilterFacet.content)
                            selector("Sort", selection: $filters.sort).id(SearchFilterFacet.sort)
                            selector("Results", selection: $filters.object).id(SearchFilterFacet.results)
                            selector("Access", selection: $filters.audience).id(SearchFilterFacet.access)
                            if !people.isEmpty {
                                selector("People by", selection: $filters.personRole).id(SearchFilterFacet.person)
                                row("Person") {
                                    optionsMenu("Person", selection: $filters.personID,
                                                choices: [SearchFilterOption(value: nil as UUID?, title: "Anyone")] + people.map {
                                        SearchFilterOption(value: Optional($0.id), title: $0.name)
                                    })
                                }
                            }
                            selector("Date field", selection: $filters.dateField).id(SearchFilterFacet.date)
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
                    .onAppear {
                        if let initialFacet, initialFacet != .person || !people.isEmpty {
                            proxy.scrollTo(initialFacet, anchor: .top)
                        }
                    }
                }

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
            optionsMenu(title, selection: selection, choices: Option.allCases.map {
                SearchFilterOption(value: $0, title: $0.rawValue)
            })
        }
    }

    private func optionsMenu<Value: Hashable>(_ title: String, selection: Binding<Value>,
                                              choices: [SearchFilterOption<Value>]) -> some View {
        let selected = choices.first { $0.value == selection.wrappedValue }
        return Menu {
            ForEach(choices, id: \.value) { choice in
                Button {
                    selection.wrappedValue = choice.value
                } label: {
                    if choice.value == selection.wrappedValue {
                        Label(choice.title, systemImage: "checkmark")
                    } else {
                        Text(choice.title)
                    }
                }
            }
        } label: {
            HStack(spacing: Style.Spacing.x2) {
                Text(selected?.title ?? "Select")
                    .font(Style.Typography.body())
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Style.Color.linkAccent)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(selected?.title ?? "")
    }

    private func row<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Style.Spacing.x2) {
                label(title).fixedSize(horizontal: true, vertical: false)
                Spacer()
                value()
            }
            VStack(alignment: .leading, spacing: 0) { label(title); value() }
        }
        .frame(maxWidth: .infinity, minHeight: Style.Icon.actionHit, alignment: .leading)
        .padding(.vertical, Style.Spacing.base)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.primaryText)
            .fixedSize(horizontal: false, vertical: true)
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

private struct SearchFilterOption<Value: Hashable> {
    let value: Value
    let title: String
}

import SwiftUI

struct SearchFiltersSheet: View {
    let facet: SearchFilterFacet
    let collections: [Collection]
    let people: [SearchPerson]
    let onDismiss: () -> Void
    let apply: (SearchFilters) -> Void

    @State private var filters: SearchFilters
    private let calendar = Calendar.current

    init(facet: SearchFilterFacet, filters: SearchFilters, collections: [Collection], people: [SearchPerson],
         onDismiss: @escaping () -> Void, apply: @escaping (SearchFilters) -> Void) {
        self.facet = facet
        _filters = State(initialValue: filters)
        self.collections = collections
        self.people = people
        self.onDismiss = onDismiss
        self.apply = apply
    }

    var body: some View {
        EntryPartialSheet(title: facet.label, contentHandlesScrolling: true, onDismiss: onDismiss) {
            VStack(spacing: Style.Spacing.x2) {
                IntrinsicSheetScroll {
                    VStack(alignment: .leading, spacing: 0) { options }
                        .padding(.horizontal, Style.Layout.entryContentPadding)
                        .padding(.top, Style.Spacing.x2)
                        .accessibilityIdentifier("search-facet-\(facet.rawValue)")
                }
                .frame(maxHeight: 428)

                EntryPartialSheetPrimary(title: "Apply filter", disabled: invalidDateRange) {
                    apply(filters)
                }
                .accessibilityIdentifier("apply-search-filters")
            }
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
        }
    }

    private var invalidDateRange: Bool {
        guard facet == .date, let from = filters.from, let until = filters.until else { return false }
        return until <= from
    }

    @ViewBuilder
    private var options: some View {
        switch facet {
        case .collection:
            option("All collections", value: nil, selection: $filters.collectionID)
            ForEach(collections) { collection in
                option(collectionPath(collection), value: Optional(collection.id), selection: $filters.collectionID)
            }
        case .content:
            optionsList(selection: $filters.content)
        case .results:
            optionsList(selection: $filters.object)
        case .access:
            optionsList(selection: $filters.audience)
        case .person:
            if !people.isEmpty {
                selector("People by", selection: $filters.personRole)
            }
            option("Anyone", value: nil, selection: $filters.personID)
            ForEach(people) { person in
                option(person.name, value: Optional(person.id), selection: $filters.personID)
            }
        case .date:
            selector("Date field", selection: $filters.dateField)
            dateRow("From", date: $filters.from, exclusiveEnd: false)
            dateRow("Through", date: $filters.until, exclusiveEnd: true)
            Button("Clear dates") { filters = filters.applying(.date, from: .init()) }
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.linkAccent)
                .frame(minHeight: Style.Icon.actionHit)
                .disabled(filters.from == nil && filters.until == nil && filters.dateField == .created)
        case .sort:
            optionsList(selection: $filters.sort)
        }
    }

    private func optionsList<Option: CaseIterable & RawRepresentable & Hashable>(
        selection: Binding<Option>
    ) -> some View where Option.RawValue == String {
        ForEach(Array(Option.allCases), id: \.self) { choice in
            option(choice.rawValue, value: choice, selection: selection)
        }
    }

    private func option<Value: Hashable>(_ title: String, value: Value, selection: Binding<Value>) -> some View {
        let selected = selection.wrappedValue == value
        return Button { selection.wrappedValue = value } label: {
            HStack(spacing: Style.Spacing.x3) {
                label(title)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Style.Color.linkAccent)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Style.Spacing.base)
            .frame(minHeight: Style.Icon.actionHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func selector<Option: CaseIterable & RawRepresentable & Hashable>(
        _ title: String, selection: Binding<Option>
    ) -> some View where Option.RawValue == String {
        row(title) {
            Menu {
                ForEach(Array(Option.allCases), id: \.self) { choice in
                    Button {
                        selection.wrappedValue = choice
                    } label: {
                        if choice == selection.wrappedValue {
                            Label(choice.rawValue, systemImage: "checkmark")
                        } else {
                            Text(choice.rawValue)
                        }
                    }
                }
            } label: {
                HStack(spacing: Style.Spacing.x2) {
                    Text(selection.wrappedValue.rawValue)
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
            .accessibilityValue(selection.wrappedValue.rawValue)
        }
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

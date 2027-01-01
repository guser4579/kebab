import SwiftUI

struct CollectionNameSheet: View {
    enum Mode {
        case create(parentID: UUID? = nil)
        case rename(Collection)

        var title: String {
            switch self {
            case .create: parentID == nil ? "Name collection" : "Name sub-collection"
            case .rename: parentID == nil ? "Rename collection" : "Rename sub-collection"
            }
        }

        var actionTitle: String {
            switch self {
            case .create: parentID == nil ? "Create collection" : "Create sub-collection"
            case .rename: "Save changes"
            }
        }

        var parentID: UUID? {
            switch self {
            case .create(let parent): parent
            case .rename(let collection): collection.parentId
            }
        }

        var originalName: String? {
            if case .rename(let collection) = self { return collection.name }
            return nil
        }
    }

    let mode: Mode
    let sheet: PartialSheetActions
    let onSuccess: (Collection) -> Void
    let onPersisted: () -> Void

    @EnvironmentObject private var collections: CollectionsViewModel
    @EnvironmentObject private var notices: TransientNoticeCenter
    @State private var name: String
    @State private var isSubmitting = false
    @State private var didAutofocus = false
    @State private var nameEditIntent = false
    @State private var saveError: String?
    @FocusState private var isFocused: Bool

    init(mode: Mode, sheet: PartialSheetActions, onSuccess: @escaping (Collection) -> Void,
         onPersisted: @escaping () -> Void = {}) {
        self.mode = mode
        self.sheet = sheet
        self.onSuccess = onSuccess
        self.onPersisted = onPersisted
        _name = State(initialValue: mode.originalName ?? "")
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isDuplicate: Bool {
        guard let parentID = mode.parentID, !trimmedName.isEmpty else { return false }
        let candidate = trimmedName.lowercased()
        // A case-only rename of the current collection is valid.
        guard candidate != mode.originalName?.lowercased() else { return false }
        return collections.subCollections(for: parentID).contains { $0.name.lowercased() == candidate }
    }

    private var canSubmit: Bool {
        !isSubmitting && !trimmedName.isEmpty && trimmedName != mode.originalName && !isDuplicate
    }

    var body: some View {
        EntryPartialSheet(title: mode.title, contentHandlesScrolling: true, onDismiss: { sheet.dismiss() }) {
            IntrinsicSheetScroll {
                VStack(spacing: 0) {
                    TextField("Collection name", text: Binding(get: { name }, set: {
                        name = $0
                        nameEditIntent.toggle()
                    }),
                              prompt: Text("Collection name").foregroundStyle(Style.Color.tertiary))
                        .frame(minHeight: 20)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit(submit)
                        .entryPartialSheetField()
                        .padding(.horizontal, Style.Layout.entryContentPadding)
                        .accessibilityIdentifier("collection-name-field")

                    VerticalReveal(isExpanded: isDuplicate && !isSubmitting, animationTrigger: nameEditIntent) {
                        Text("A sub-collection with this name already exists.")
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.destructive)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .padding(.top, Style.Spacing.x2)
                    }

                    EntryPartialSheetPrimary(title: mode.actionTitle, disabled: !canSubmit, action: submit)
                        .accessibilityIdentifier("collection-name-submit")
                        .padding(.top, Style.Spacing.x4)
                }
                .padding(.top, Style.Spacing.x4)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            }
        }
        .task(id: sheet.isReadyForFocus) {
            guard sheet.isReadyForFocus, !didAutofocus, !Task.isCancelled else { return }
            didAutofocus = true
            isFocused = true
        }
        .alert("Couldn't create collection", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func submit() {
        guard canSubmit, sheet.isDisplaying else { return }
        isSubmitting = true
        let submittedName = trimmedName
        switch mode {
        case .create(let parentID):
            Task {
                let created: Collection?
                if let parentID {
                    created = await collections.createSubcollection(parentId: parentID, name: submittedName)
                } else {
                    created = await collections.createCollection(name: submittedName)
                }
                guard sheet.isDisplaying else { return }
                if let created {
                    onSuccess(created)
                    sheet.dismiss()
                } else {
                    isSubmitting = false
                    saveError = collections.errorMessage ?? "Something went wrong."
                }
            }
        case .rename(let collection):
            let renamed = collections.applyLocalRename(id: collection.id, name: submittedName) ?? collection
            onSuccess(renamed)
            sheet.dismiss()
            Task {
                if await collections.persistRename(id: collection.id, name: submittedName, rollbackTo: collection) {
                    onPersisted()
                } else {
                    notices.show("Couldn’t rename")
                }
            }
        }
    }
}

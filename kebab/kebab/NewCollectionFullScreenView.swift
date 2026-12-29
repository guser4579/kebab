import SwiftUI
import UIKit

struct NewCollectionFullScreenView: View {

    @ObservedObject var collectionsViewModel: CollectionsViewModel
    let onDismiss: () -> Void

    /// Overrides the sheet header title (e.g. "New sub-collection").
    var title: String = "New collection"
    /// When non-nil, creates a sub-collection under this parent instead of a top-level collection.
    var parentId: UUID? = nil
    /// Sibling sub-collection names used for live duplicate validation (case-insensitive).
    /// Leave empty for top-level collection creation (no duplicate check).
    var existingSiblingNames: [String] = []
    /// When non-nil this surface renames the given collection instead of
    /// creating one: the field is prefilled with its current name and the
    /// tick requires an actual change. Same layout, keyboard behavior, and
    /// controls as creation — one naming surface for all four flows.
    var renameTarget: Collection? = nil
    /// Called with the created (or renamed) collection after a successful
    /// submit, before dismissal — lets owners navigate into it or refresh.
    /// For renames this fires immediately with the optimistic row.
    var onSuccess: ((Collection) -> Void)? = nil
    /// Rename only: fires once the backend accepts the rename — owners run
    /// work that must see server truth (warm-scope revalidation) here, never
    /// in `onSuccess`, which now precedes persistence.
    var onPersisted: (() -> Void)? = nil

    /// Post-dismissal failure surface for the local-first rename path.
    @EnvironmentObject private var noticeCenter: TransientNoticeCenter

    @State private var name: String = ""
    @State private var isCreating = false
    @State private var isClosing = false
    @State private var createErrorMessage: String?
    /// Set to true immediately before `isCreating` is cleared on the success path.
    /// Prevents a re-render triggered by `isCreating = false` from briefly evaluating
    /// `isDuplicate = true` against the freshly reloaded sibling list — before
    /// `onDismiss()` has had a chance to close the sheet.
    @State private var hasSubmittedSuccessfully = false

    @FocusState private var isFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when trimmed name matches a sibling, case-insensitively.
    /// Suppressed during submission (`isCreating`) and after a successful submit
    /// (`hasSubmittedSuccessfully`) so the re-render caused by clearing `isCreating`
    /// cannot flash a false duplicate against the freshly reloaded sibling list.
    private var isDuplicate: Bool {
        guard !trimmedName.isEmpty, !isCreating, !hasSubmittedSuccessfully else { return false }
        let lower = trimmedName.lowercased()
        // A case-only change of a rename target's own name is never a
        // duplicate of itself.
        if let renameTarget, lower == renameTarget.name.lowercased() {
            return false
        }
        return existingSiblingNames.contains { $0.lowercased() == lower }
    }

    private var tickInteractive: Bool {
        guard !trimmedName.isEmpty, !isDuplicate, !isCreating, !isClosing else { return false }
        // Renaming requires an actual change.
        if let renameTarget, trimmedName == renameTarget.name {
            return false
        }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {
            createHeader

            TextField(
                (parentId != nil || renameTarget?.parentId != nil)
                    ? "Sub-collection name" : "Collection name",
                text: $name
            )
                .font(Style.Typography.body())
                .foregroundColor(Style.Color.primaryText)
                .tint(Style.Color.composerSend)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
                .focused($isFocused)

            if isDuplicate {
                Text("A sub-collection with this name already exists.")
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.destructive)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, 8)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Style.Color.background)
        .ignoresSafeArea(edges: [.top, .bottom])
        .alert(
            renameTarget == nil ? "Couldn't create collection" : "Couldn't rename collection",
            isPresented: Binding(
            get: { createErrorMessage != nil },
            set: { if !$0 { createErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {
                createErrorMessage = nil
            }
        } message: {
            if let createErrorMessage {
                Text(createErrorMessage)
            }
        }
        .task {
            // Rename starts from the existing name, ready to edit.
            if let renameTarget, name.isEmpty {
                name = renameTarget.name
            }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled, !isClosing else { return }
            isFocused = true
        }
        .onDisappear { isClosing = true }
    }

    private var createHeader: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            ZStack {
                Text(title)
                    .font(Style.Typography.face(16, .medium))
                    .foregroundColor(Style.Color.primaryText)

                HStack {
                    Button(action: close) {
                        Icon("close")
                            .foregroundColor(Style.Color.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close collection editor")

                    Spacer(minLength: 0)

                    Button {
                        Task { await handleCreate() }
                    } label: {
                        Icon("tick-02")
                            .foregroundColor(
                                tickInteractive
                                    ? Style.Color.composerSend
                                    : Style.Color.disabledForeground
                            )
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Save collection")
                    .disabled(!tickInteractive)
                }
                .padding(.horizontal, Style.Spacing.x4)
                .frame(height: 24, alignment: .center)
            }
            .frame(height: 24)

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

    private func close() {
        guard !isClosing else { return }
        isClosing = true
        isFocused = false
        onDismiss()
    }

    @MainActor
    private func handleCreate() async {
        guard tickInteractive else { return }

        isCreating = true

        if let renameTarget {
            // Rename path — local-first: the row renames and the surface
            // dismisses in the same beat; persistence runs behind with
            // rollback + transient notice on a genuine failure.
            hasSubmittedSuccessfully = true
            isCreating = false
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil, from: nil, for: nil
            )
            let renamed = collectionsViewModel.applyLocalRename(
                id: renameTarget.id,
                name: trimmedName
            ) ?? renameTarget
            onSuccess?(renamed)
            close()
            let viewModel = collectionsViewModel
            let persisted = onPersisted
            let notices = noticeCenter
            let newName = trimmedName
            Task {
                let ok = await viewModel.persistRename(
                    id: renameTarget.id,
                    name: newName,
                    rollbackTo: renameTarget
                )
                if ok {
                    persisted?()
                } else {
                    notices.show("Couldn\u{2019}t rename")
                }
            }
        } else if let parentId {
            // Sub-collection creation path
            let created = await collectionsViewModel.createSubcollection(
                parentId: parentId,
                name: trimmedName
            )
            guard !isClosing else { return }
            if let created {
                // Raise the success flag BEFORE clearing isCreating so the re-render
                // that isCreating = false triggers cannot briefly evaluate isDuplicate
                // against the freshly reloaded sibling list.
                hasSubmittedSuccessfully = true
                isCreating = false
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil, from: nil, for: nil
                )
                onSuccess?(created)
                close()
            } else {
                isCreating = false
                createErrorMessage = collectionsViewModel.errorMessage ?? "Something went wrong."
            }
        } else {
            // Top-level collection creation path
            let created = await collectionsViewModel.createCollection(name: trimmedName)
            guard !isClosing else { return }
            if let created {
                hasSubmittedSuccessfully = true
                isCreating = false
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil, from: nil, for: nil
                )
                onSuccess?(created)
                close()
            } else {
                isCreating = false
                createErrorMessage = collectionsViewModel.errorMessage ?? "Something went wrong."
            }
        }
    }
}

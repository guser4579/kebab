//
//  EditEntryFullScreenView.swift
//  kebab
//

import SwiftUI
import UIKit

// The editor internals (FocusingTextView + FullScreenTextEditor) live in
// FullScreenTextEditor.swift, shared with the full-screen composer.

// MARK: - Full-screen edit

struct EditEntryFullScreenView: View {

    let entry: Entry
    let initialText: String
    @ObservedObject var feedViewModel: FeedViewModel
    let onDismiss: () -> Void
    /// Called once the backend accepts the edit (resume-signal recording).
    var onPersistSuccess: (() -> Void)?
    /// Called if persistence fails after dismissal.
    var onPersistFailure: (() -> Void)?

    @State private var text: String
    @State private var hasSubmitted = false
    @State private var sharedSaveError: String?

    init(
        entry: Entry,
        initialText: String,
        feedViewModel: FeedViewModel,
        onDismiss: @escaping () -> Void,
        onPersistSuccess: (() -> Void)? = nil,
        onPersistFailure: (() -> Void)? = nil
    ) {
        self.entry = entry
        self.initialText = initialText
        self.feedViewModel = feedViewModel
        self.onDismiss = onDismiss
        self.onPersistSuccess = onPersistSuccess
        self.onPersistFailure = onPersistFailure
        _text = State(initialValue: initialText)
    }

    private var trimmedOriginal: String {
        initialText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDraft: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Save control: never persist empty trimmed text; allow tick when unchanged to dismiss only.
    private var tickInteractive: Bool {
        !trimmedDraft.isEmpty && !hasSubmitted
    }

    private var needsBackendSave: Bool {
        trimmedDraft != trimmedOriginal
    }

    var body: some View {
        VStack(spacing: 0) {
            editHeader
            if let sharedSaveError {
                Text(sharedSaveError)
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, 12)
            }

            // Read-only attachment context: editing mutates text only, so
            // attachments are shown (same treatment as the composer) but not
            // removable here — they can never be destroyed by an edit.
            if entry.linkAttachment != nil || !entry.imageAttachments.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if let link = entry.linkAttachment, let url = URL(string: link.url) {
                        HStack(spacing: 6) {
                            LinkFavicon(faviconURL: url.faviconURL, size: Style.Icon.glyphSmall) {
                                Icon("link-02", glyphSize: Style.Icon.glyphSmall)
                                    .foregroundColor(Style.Color.secondary)
                            }
                            .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                            Text(url.rootDomainDisplay)
                                .font(Style.Typography.meta())
                                .foregroundColor(Style.Color.primaryText)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(
                            Capsule()
                                .fill(Style.Color.composerBackground)
                                .overlay(Capsule().stroke(Style.Color.separator, lineWidth: 1))
                        )
                    }

                    if !entry.imageAttachments.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(entry.imageAttachments, id: \.url) { attachment in
                                    JournalThumbnail(reference: attachment.url)
                                        .frame(width: 56, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
            }

            // Root thoughts only: comments keep plain text, no bar, no styling.
            FullScreenTextEditor(text: $text, formatting: entry.parent_id == nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
                .padding(.bottom, 16)
                .background(Style.Color.background)
                // With the bar, text scrolls behind the glass; the editor
                // insets its own content from the keyboard.
                .ignoresSafeArea(entry.parent_id == nil ? .keyboard : [], edges: .bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Style.Color.background)
        // Container edges only — `.all` would also ignore the keyboard region
        // and break keyboard avoidance for the editor (see ComposerFullScreen).
        .ignoresSafeArea(.container, edges: [.top, .bottom])
    }

    private var editHeader: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            ZStack {
                Text("Edit")
                    .font(Style.Typography.face(16, .medium))
                    .foregroundColor(Style.Color.primaryText)

                HStack {
                    Button {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        onDismiss()
                    } label: {
                        Icon("close")
                            .foregroundColor(Style.Color.secondary)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Button {
                        handlePrimaryAction()
                    } label: {
                        Icon("tick-02")
                            .foregroundColor(
                                tickInteractive
                                ? Style.Color.composerSend
                                : Style.Color.secondary.opacity(0.35)
                            )
                    }
                    .buttonStyle(.plain)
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

    @MainActor
    private func handlePrimaryAction() {
        guard tickInteractive else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if needsBackendSave {
            hasSubmitted = true
            let write = feedViewModel.updateEntryContent(entry: entry, content: trimmedDraft)
            if entry.share_context_id != nil {
                sharedSaveError = nil
                feedViewModel.persistThreadChange(rootId: entry.root_id) {
                    if await write.value {
                        onPersistSuccess?()
                        onDismiss()
                    } else {
                        hasSubmitted = false
                        sharedSaveError = feedViewModel.errorMessage ?? "Couldn’t save this edit."
                    }
                }
                return
            }
            let persistSuccess = onPersistSuccess
            let persistFailure = onPersistFailure
            feedViewModel.persistThreadChange(rootId: entry.root_id) {
                if await write.value {
                    persistSuccess?()
                } else {
                    persistFailure?()
                }
            }
        }
        onDismiss()
    }
}

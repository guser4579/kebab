//
//  ComposerFullScreenView.swift
//  kebab
//

import SwiftUI
import UIKit

/// The composer's maximum-accommodation state: the same draft (text and
/// attachments are bindings into the owner's single draft source), full
/// screen. Entering never saves or forks the draft; X returns it to the
/// inline composer unchanged; send follows the exact same submission path
/// as the inline send button.
struct ComposerFullScreenView: View {

    @Binding var text: String
    @ObservedObject var photoDraft: ComposerPhotoDraft
    /// Same staged link as the inline composer — one draft, every state.
    @Binding var attachedLink: URL?
    /// Same staged files as the inline composer.
    @ObservedObject var fileStager: ComposerFileStager
    /// Returns true once the owner has enqueued the draft.
    let onSend: () -> Bool
    /// Collapse back to the inline composer, draft intact.
    let onDismiss: () -> Void

    private var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !photoDraft.slots.isEmpty
            || !fileStager.files.isEmpty
            || attachedLink != nil
    }

    private var canSend: Bool {
        hasContent && !fileStager.isStaging && !photoDraft.blocksSend
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if attachedLink != nil || photoDraft.restoreFailed || !photoDraft.slots.isEmpty || !fileStager.files.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if let url = attachedLink {
                        ComposerLinkChip(url: url) {
                            attachedLink = nil
                        }
                    }
                    if photoDraft.restoreFailed || !photoDraft.slots.isEmpty {
                        ComposerThumbnailStrip(draft: photoDraft)
                    }
                    if !fileStager.files.isEmpty {
                        ComposerFileStrip(stager: fileStager)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
            }

            FullScreenTextEditor(
                text: $text,
                formatting: true,
                onPasteImages: { photoDraft.add(images: $0) },
                onPasteLink: { url in
                    attachedLink = url
                }
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, Style.Layout.entryContentPadding)
                .padding(.top, 16)
                .padding(.bottom, 16)
                .background(Style.Color.background)
                // Text scrolls behind the glass formatting bar; the editor
                // insets its own content from the keyboard.
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Style.Color.background)
        // Container edges only: the bare `.all` regions default also ignored
        // the KEYBOARD safe area, which disabled keyboard avoidance entirely —
        // long drafts ran beneath the keyboard with no way to reach them.
        .ignoresSafeArea(.container, edges: [.top, .bottom])
    }

    func sendIfNeeded() {
        guard canSend, onSend() else { return }
        text = ""
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        onDismiss()
    }

    private var header: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            ZStack {
                Text("New entry")
                    .font(Style.Typography.face(16, .medium))
                    .foregroundColor(Style.Color.primaryText)

                HStack {
                    Button {
                        // Collapse only — the draft flows back to the inline
                        // composer through the shared bindings.
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil, from: nil, for: nil
                        )
                        onDismiss()
                    } label: {
                        // Inward chevrons: this surface collapses back into
                        // the inline composer rather than closing outright —
                        // the inverse of the inline expand affordance. Every
                        // other full-screen sheet keeps its X.
                        Icon("chevrons-collapse")
                            .foregroundColor(Style.Color.secondary)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Button(action: sendIfNeeded) {
                        Icon("arrow-up")
                            .foregroundColor(
                                canSend
                                    ? Style.Color.composerSend
                                    : Style.Color.secondary.opacity(0.35)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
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
}

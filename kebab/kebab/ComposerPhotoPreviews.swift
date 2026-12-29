import SwiftUI

struct ComposerPreviewRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Style.Spacing.x2, content: content)
        }
        .frame(height: 72)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollDismissesKeyboard(.never)
        .accessibilityIdentifier("composer-attachment-previews")
    }
}

struct ComposerPhotoPreview: View {
    enum Source {
        case draft(ComposerPhotoDraft.Slot)
        case posted(String)
    }

    let source: Source
    let number: Int
    var remove: (() -> Void)?
    var retry: (() -> Void)?

    private var state: String? {
        guard case .draft(let slot) = source, slot.image == nil else { return nil }
        return slot.unavailable ? "Unavailable" : "Preparing"
    }

    var body: some View {
        preview
            .frame(width: 96, height: 72)
            .background(Style.Color.composerBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Selected photo \(number)")
            .accessibilityValue(state ?? "Ready")
            .accessibilityAddTraits(.isImage)
            .overlay(alignment: .topTrailing) {
                if let remove {
                    action("xmark.circle.fill", alignment: .topTrailing, perform: remove)
                        .accessibilityLabel("Remove photo")
                        .accessibilityHint("Removes photo \(number) from this draft")
                        .accessibilityIdentifier("composer-remove-photo-\(number)")
                }
            }
            .overlay(alignment: .topLeading) {
                if case .draft(let slot) = source, slot.unavailable, let retry {
                    action("arrow.clockwise.circle.fill", alignment: .topLeading, perform: retry)
                        .accessibilityLabel("Retry photo \(number)")
                        .accessibilityHint("Prepares this photo again or lets you choose a replacement")
                }
            }
    }

    @ViewBuilder
    private var preview: some View {
        switch source {
        case .draft(let slot):
            if let image = slot.image {
                Image(uiImage: image.image).resizable().scaledToFill()
            } else if slot.unavailable {
                Image(systemName: "photo.badge.exclamationmark")
                    .foregroundStyle(Style.Color.secondary)
                    .padding(.top, Style.Spacing.x3)
            } else {
                ProgressView()
            }
        case .posted(let reference):
            JournalThumbnail(reference: reference)
        }
    }

    private func action(_ icon: String, alignment: Alignment, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Style.Color.mediaControlForeground, Style.Color.mediaControlBackground)
                .padding(4)
                .frame(width: 44, height: 44, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ComposerPhotoDraftRecovery: View {
    @ObservedObject var photos: ComposerPhotoDraft

    var body: some View {
        HStack(spacing: Style.Spacing.x2) {
            Label("Photos unavailable", systemImage: "photo.badge.exclamationmark")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
            Button("Retry", action: photos.restore)
                .accessibilityLabel("Retry saved photos")
                .frame(minWidth: 44, minHeight: 44)
            Button(action: photos.discardUnavailableDraft) {
                Image(systemName: "xmark.circle.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Remove unavailable photos")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Style.Color.linkAccent)
    }
}

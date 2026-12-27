//
//  EntryImageGridView.swift
//  kebab
//

import SwiftUI

/// Renders an entry's image attachments as a horizontal strip of uniform
/// cards (never a grid), scrolling sideways when they overflow the row.
/// Tapping any image opens a full-screen pager.
struct EntryImageStripView: View {

    let attachments: [EntryAttachment]

    private struct ViewerState: Identifiable {
        let id: Int
    }

    @State private var viewer: ViewerState?

    private let cornerRadius: CGFloat = 12
    private let cellSpacing: CGFloat = 8
    // The old 2x2 grid cell (~177x140) scaled by 1.25 - every image renders
    // at this size regardless of count.
    private let cellWidth: CGFloat = 221
    private let cellHeight: CGFloat = 175

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: cellSpacing) {
                ForEach(attachments.indices, id: \.self) { index in
                    cell(index)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.horizontal])
        .frame(height: cellHeight)
        .fullScreenCover(item: $viewer) { state in
            ImageViewerView(attachments: attachments, initialIndex: state.id)
        }
    }

    private func cell(_ index: Int) -> some View {
        Button {
            viewer = ViewerState(id: index)
        } label: {
            Rectangle()
                .fill(Style.Color.separator)
                .overlay {
                    JournalThumbnail(reference: attachments[index].url)
                }
                .frame(width: cellWidth, height: cellHeight)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(Style.Color.separator, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Full-screen viewer

/// Photos-style pager: each page zooms (pinch, double-tap) and a vertical
/// drag at 1× swipes the viewer away. The cover's own background is clear —
/// the black is drawn here so it can fade during that drag and let the entry
/// underneath show through.
private struct ImageViewerView: View {

    let attachments: [EntryAttachment]
    let initialIndex: Int

    @Environment(\.dismiss) private var dismiss
    @State private var currentIndex: Int
    /// 0 at rest → 1 when the background and close button have faded out.
    @State private var dismissProgress: CGFloat = 0

    init(attachments: [EntryAttachment], initialIndex: Int) {
        self.attachments = attachments
        self.initialIndex = initialIndex
        _currentIndex = State(initialValue: initialIndex)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .opacity(1 - dismissProgress)
                .ignoresSafeArea()

            TabView(selection: $currentIndex) {
                ForEach(Array(attachments.enumerated()), id: \.offset) { index, attachment in
                    JournalImage(reference: attachment.url) { image in
                        if let image {
                            ZoomableImageView(image: image, isCurrent: index == currentIndex, onDismissDrag: handleDismissDrag)
                        } else {
                            ProgressView().tint(Style.Color.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: attachments.count > 1 ? .automatic : .never))
            .ignoresSafeArea()

            Button {
                dismiss()
            } label: {
                Icon("close")
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .glassEffect(.regular.tint(.black.opacity(0.4)), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .padding(.trailing, Style.Spacing.x4)
            .opacity(1 - dismissProgress)
        }
        .presentationBackground(.clear)
    }

    private func handleDismissDrag(_ event: DismissDragEvent) {
        switch event {
        case .changed(let progress):
            dismissProgress = progress
        case .cancelled:
            withAnimation(.spring(duration: 0.35)) { dismissProgress = 0 }
        case .committed(let duration):
            withAnimation(.easeOut(duration: duration)) { dismissProgress = 1 }
        case .finished:
            // The image already left; the cover must go without its own
            // slide-down stacked on top.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
        }
    }
}

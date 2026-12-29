//
//  TransientNotice.swift
//  kebab
//

import Combine
import SwiftUI
import UIKit

/// Lightweight transient messages (e.g. "Failed to delete") rendered as a
/// floating capsule above the composer — never a modal. Owned by MainAppView
/// and injected into the environment so pushed screens (entry detail) can
/// surface a failure from a place that still exists after they dismiss.
@MainActor
final class TransientNoticeCenter: ObservableObject {

    @Published private(set) var notice: Notice?

    struct Notice {
        let message: String
        let tone: FeedbackToast.Tone
    }
    private var clearTask: Task<Void, Never>?

    func show(_ message: String, tone: FeedbackToast.Tone = .neutral, announce: Bool = true) {
        if announce { AccessibilityNotification.Announcement(message).post() }
        clearTask?.cancel()
        withAnimation(Style.Animation.feedback(reduceMotion: UIAccessibility.isReduceMotionEnabled)) {
            notice = Notice(message: message, tone: tone)
        }
        clearTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            withAnimation(Style.Animation.feedback(reduceMotion: UIAccessibility.isReduceMotionEnabled)) {
                self.notice = nil
            }
            self.clearTask = nil
        }
    }
}

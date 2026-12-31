import Foundation
import OSLog

/// Local unified logging only. Stage names and timings are public. Account,
/// entry, receipt and device identifiers never enter this logger.
nonisolated enum LatencyDiagnostics {
    enum Stage: String {
        case launch, authReady, authOffline, cachedFeed, firstCachedFeed, firstAuthorizedFeed
        case feedResponse, feedReconciled, realtimeCommitted, activityApplied, exactExposure
        case readCommitted, badgeReconciled, wakeReceived, localAlertScheduled, reminderForeground
        case notificationTap
    }

    static let clock = ContinuousClock()
    static let launchStart = clock.now
    private static let log = Logger(subsystem: "com.sean.kebab", category: "Latency")

    static func mark(_ stage: Stage, since start: ContinuousClock.Instant? = nil, count: Int = 0) {
        let milliseconds = start.map { elapsedMS($0.duration(to: clock.now)) } ?? 0
        log.notice("stage=\(stage.rawValue, privacy: .public) elapsed_ms=\(milliseconds, privacy: .public) count=\(count, privacy: .public)")
    }

    static func realtime(commit: Date) {
        let milliseconds = Int((Date.now.timeIntervalSince(commit) * 1000).rounded())
        log.notice("stage=\(Stage.realtimeCommitted.rawValue, privacy: .public) commit_to_receive_ms=\(milliseconds, privacy: .public)")
    }

    private static func elapsedMS(_ duration: Duration) -> Int64 {
        let parts = duration.components
        return parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000
    }
}

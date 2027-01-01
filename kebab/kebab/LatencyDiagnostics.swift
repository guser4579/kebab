import Foundation
import OSLog

/// Local unified logging only. Stage names and timings are public. Account,
/// entry, receipt and device identifiers never enter this logger.
nonisolated enum LatencyDiagnostics {
    enum Stage: String {
        case launch, sceneInitialized, authReady, authOffline, cacheReadStarted, cacheReadFinished
        case cachedFeed, firstCachedFeed, firstAuthorizedFeed, firstFeedLayout, feedInputAccepted
        case feedHydrationStarted, feedResponse, feedReconciled, realtimeSubscribed, realtimeCommitted
        case activityOpenRequested, activityFirstContent, activityApplied, activityPreviewsApplied
        case exactExposure, readCommitted, badgeReconciled, wakeReceived
        case reminderForeground, notificationTap
        case threadColdStart, threadSnapshotShown, coherentThreadApplied, activitySnapshotShown
        case searchEvaluated, searchTargetPrepared, searchResultsVisible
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

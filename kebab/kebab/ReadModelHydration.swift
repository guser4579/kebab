import Foundation

/// Bounds a coherent foreground read while preserving cancellation on navigation
/// and allowing known snapshots to remain available during reconciliation.
enum ReadModelHydration {
    private static let timeout: Duration = .seconds(12)

    static func withDeadline<Value: Sendable>(
        _ read: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { @MainActor in try await read() }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw CancellationError() }
            return result
        }
    }
}

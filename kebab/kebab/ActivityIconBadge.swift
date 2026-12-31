import Foundation
import UserNotifications

/// Projects the current account's authoritative inbox onto the system icon.
/// The stored binding identifies a login on this installation, never a count.
@MainActor
final class ActivityIconBadge {
    private struct Binding: Codable, Equatable {
        let viewer: UUID
        let nonce: UUID
    }

    private static let bindingKey = "kebab.notification.badge-binding"
    private let defaults: UserDefaults
    private let write: (Int) async -> Void
    private var binding: Binding?
    private var revision = 0
    private var writer: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, write: ((Int) async -> Void)? = nil) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.bindingKey) {
            binding = try? JSONDecoder().decode(Binding.self, from: data)
        }
        self.write = write ?? { count in
            let center = UNUserNotificationCenter.current()
            if count != 0 {
                guard await center.notificationSettings().badgeSetting == .enabled else { return }
            }
            try? await center.setBadgeCount(count)
        }
    }

    func activate(viewer: UUID) {
        guard binding?.viewer != viewer else { return }
        let next = Binding(viewer: viewer, nonce: UUID())
        binding = next
        defaults.set(try? JSONEncoder().encode(next), forKey: Self.bindingKey)
        revision += 1
        enqueue(0)
    }

    func nonce(for viewer: UUID) -> UUID? {
        binding?.viewer == viewer ? binding?.nonce : nil
    }

    @discardableResult
    func clear() -> Task<Void, Never> {
        binding = nil
        defaults.removeObject(forKey: Self.bindingKey)
        revision += 1
        return enqueue(0)
    }

    func reconcile(viewer: UUID, fetch: () async throws -> Int) async throws -> Int? {
        guard let expected = binding, expected.viewer == viewer else { return nil }
        revision += 1
        let request = revision
        let count = try await fetch()
        guard !Task.isCancelled, revision == request, binding == expected else { return nil }
        await enqueue(count, for: expected).value
        return revision == request && binding == expected ? count : nil
    }

    /// Await a write already in flight before applying a newer result or
    /// clearing on sign-out. An old account's suspended writes cannot win.
    @discardableResult
    private func enqueue(_ count: Int, for binding: Binding? = nil) -> Task<Void, Never> {
        let previous = writer
        let write = write
        let task = Task { [weak self] in
            await previous?.value
            guard let self, binding == nil || self.binding == binding else { return }
            await write(count)
        }
        writer = task
        return task
    }
}

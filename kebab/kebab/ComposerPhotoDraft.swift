import Combine
import UIKit

/// Root composer only. Slots reserve selection order before any provider or
/// encoder can suspend. The two editor presentations observe this same draft.
@MainActor
final class ComposerPhotoDraft: ObservableObject {
    struct Slot: Identifiable {
        let id: UUID
        var image: PendingImage?
        var unavailable = false
        var filename: String { id.uuidString + ".jpg" }
    }

    static let idle = ComposerPhotoDraft()
    static let limit = 4
    @Published private(set) var slots: [Slot] = []
    @Published private(set) var generation = UUID()
    @Published private(set) var restoreFailed = false
    private(set) var owner: UUID?
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private let store: OutboxStore
    var onNotice: (String) -> Void = { _ in }

    init(store: OutboxStore = OutboxStore()) { self.store = store }

    var blocksSend: Bool { restoreFailed || slots.contains { $0.image == nil } }

    private func record(for slots: [Slot], owner: UUID) -> PendingEntry {
        PendingEntry(id: generation, content: "", collectionId: nil,
                     imageFilenames: slots.filter { $0.image != nil || $0.unavailable }.map(\.filename),
                     createdAt: Date(), authorUserId: owner)
    }

    var readyRecord: PendingEntry? {
        guard let owner, !blocksSend, !slots.isEmpty else { return nil }
        return record(for: slots, owner: owner)
    }

    func configure(owner newOwner: UUID?) {
        guard owner != newOwner else { return }
        reset()
        owner = newOwner
        restore()
    }

    func restore() {
        guard let owner else { return }
        restoreFailed = false
        do {
            guard let draft = try store.loadPhotoDraft(owner: owner) else { return }
            generation = draft.id
            slots = try draft.imageFilenames.map { name in
                guard let id = UUID(uuidString: String(name.dropLast(4))),
                      name == id.uuidString + ".jpg" else { throw CocoaError(.fileReadCorruptFile) }
                var slot = Slot(id: id)
                if let data = try? Data(contentsOf: store.imageURL(for: name)), let image = UIImage(data: data) {
                    slot.image = PendingImage(image: image, jpegData: data)
                } else {
                    slot.unavailable = true
                }
                return slot
            }
        } catch {
            restoreFailed = true
            onNotice("Couldn’t open the saved photos in this draft.")
        }
    }

    func add(_ prepare: @escaping @MainActor () async -> PendingImage?) {
        guard owner != nil, !restoreFailed else { return }
        guard slots.count < Self.limit else { onNotice("You can attach up to four photos."); return }
        let slot = Slot(id: UUID())
        let draft = generation
        slots.append(slot)
        tasks[slot.id] = Task { [weak self] in
            let image = await prepare()
            guard !Task.isCancelled, let self, self.generation == draft,
                  let owner = self.owner, let index = self.slots.firstIndex(where: { $0.id == slot.id }) else { return }
            self.tasks[slot.id] = nil
            guard let image else {
                self.slots.remove(at: index)
                self.onNotice("Couldn’t import that photo.")
                return
            }
            let url = self.store.imageURL(for: slot.filename)
            do {
                try image.jpegData.write(to: url, options: .atomic)
                var updated = self.slots
                updated[index].image = image
                try self.store.writePhotoDraft(self.record(for: updated, owner: owner), owner: owner)
                self.slots = updated
            } catch {
                try? FileManager.default.removeItem(at: url)
                self.slots.remove(at: index)
                self.onNotice("Couldn’t save that photo to the draft. Please add it again.")
            }
        }
    }

    func add(images: [UIImage]) {
        for image in images { add { await PendingImage.staged(fromImage: image) } }
    }

    func remove(_ id: UUID) {
        guard let owner, let slot = slots.first(where: { $0.id == id }) else { return }
        let remaining = slots.filter { $0.id != id }
        if slot.image != nil || slot.unavailable {
            do { try store.writePhotoDraft(record(for: remaining, owner: owner), owner: owner) }
            catch { onNotice("Couldn’t remove that photo from the draft."); return }
            try? FileManager.default.removeItem(at: store.imageURL(for: slot.filename))
        }
        tasks.removeValue(forKey: id)?.cancel()
        slots = remaining
    }

    /// The outbox owns the JPEGs once enqueue has renamed the draft record.
    func didEnqueue() { reset() }

    private func reset() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        generation = UUID()
        slots = []
        restoreFailed = false
    }
}

import Combine
import UIKit

/// Slots reserve selection order before any provider or
/// encoder can suspend. The two editor presentations observe this same draft.
@MainActor
final class ComposerPhotoDraft: ObservableObject {
    typealias Preparation = @MainActor () async -> PendingImage?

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
    private var preparations: [UUID: Preparation] = [:]
    private let store: OutboxStore
    let scope: String?
    @Published private(set) var notice: String?
    var onNotice: (String) -> Void = { _ in }

    private func notify(_ message: String) {
        notice = message
        onNotice(message)
    }

    init(store: OutboxStore = OutboxStore(), scope: String? = nil) {
        self.store = store
        self.scope = scope
    }

    var blocksSend: Bool { restoreFailed || slots.contains { $0.image == nil } }

    private func record(for slots: [Slot], owner: UUID) -> PendingEntry {
        PendingEntry(id: generation, content: "", collectionId: nil,
                     imageFilenames: slots.map(\.filename),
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
        notice = nil
        do {
            guard let draft = try store.loadPhotoDraft(owner: owner, scope: scope) else { return }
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
            notify("Couldn’t open the saved photos in this draft.")
        }
    }

    func add(_ prepare: @escaping Preparation) {
        notice = nil
        guard let owner, !restoreFailed else { return }
        guard slots.count < Self.limit else { notify("You can attach up to four photos."); return }
        let slot = Slot(id: UUID())
        let updated = slots + [slot]
        do {
            // Persist the reservation before asking a picker/provider for bytes.
            // A completed JPEG is the commit point for that individual slot.
            try store.writePhotoDraft(record(for: updated, owner: owner), owner: owner, scope: scope)
            slots = updated
            startPreparation(for: slot.id, using: prepare)
        } catch {
            notify("Couldn’t add a photo to this draft.")
        }
    }

    @discardableResult
    func retry(_ id: UUID) -> Bool {
        guard let prepare = preparations[id] else { return false }
        replaceUnavailable(id, using: prepare)
        return true
    }

    func replaceUnavailable(_ id: UUID, using prepare: @escaping Preparation) {
        guard let index = slots.firstIndex(where: { $0.id == id && $0.unavailable }) else { return }
        slots[index].unavailable = false
        startPreparation(for: id, using: prepare)
    }

    private func startPreparation(for id: UUID, using prepare: @escaping Preparation) {
        notice = nil
        preparations[id] = prepare
        let draft = generation
        tasks[id] = Task { [weak self] in
            let image = await prepare()
            guard !Task.isCancelled, let self, self.generation == draft,
                  let index = self.slots.firstIndex(where: { $0.id == id }) else { return }
            self.tasks[id] = nil
            guard let image else {
                self.slots[index].unavailable = true
                self.notify("Couldn’t import that photo.")
                return
            }
            let url = self.store.imageURL(for: self.slots[index].filename)
            do {
                try image.jpegData.write(to: url, options: .atomic)
                self.slots[index].image = image
                self.preparations[id] = nil
            } catch {
                self.slots[index].unavailable = true
                self.notify("Couldn’t save that photo. Retry to keep it in this draft.")
            }
        }
    }

    func add(images: [UIImage]) {
        for image in images { add { await PendingImage.staged(fromImage: image) } }
    }

    func remove(_ id: UUID) {
        guard let owner, let slot = slots.first(where: { $0.id == id }) else { return }
        let remaining = slots.filter { $0.id != id }
        do { try store.writePhotoDraft(record(for: remaining, owner: owner), owner: owner, scope: scope) }
        catch { notify("Couldn’t remove that photo from the draft."); return }
        tasks.removeValue(forKey: id)?.cancel()
        preparations[id] = nil
        try? FileManager.default.removeItem(at: store.imageURL(for: slot.filename))
        slots = remaining
        notice = nil
    }

    func discardUnavailableDraft() {
        guard restoreFailed, let owner else { return }
        do {
            try store.writePhotoDraft(record(for: [], owner: owner), owner: owner, scope: scope)
            reset()
            notice = nil
        } catch {
            notify("Couldn’t remove the unavailable photos.")
        }
    }

    /// The outbox owns the JPEGs once enqueue has renamed the draft record.
    func didEnqueue() { reset(); notice = nil }

    private func reset() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        preparations.removeAll()
        generation = UUID()
        slots = []
        restoreFailed = false
    }
}

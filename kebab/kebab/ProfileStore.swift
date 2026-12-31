//
//  ProfileStore.swift
//  kebab
//

import Foundation
import UIKit
import Combine
import Supabase

/// Owns the signed-in user's optional profile (display name + avatar) for the
/// whole app. Cached per-user in UserDefaults (`profile_<userId>`) so Account
/// and the menu card render instantly and survive relaunch; refreshed from
/// the network on configure and whenever Account opens.
///
/// The per-account cache is purged at session end and on deletion.
@MainActor
final class ProfileStore: ObservableObject {

    @Published private(set) var displayName: String?
    @Published private(set) var avatarReference: String?
    @Published private var hasLoadedIdentity = false
    @Published private var avatarRevision: Int?
    private var editGeneration = 0

    private let repository: ProfileRepository
    private let supabase: SupabaseClient
    private var userId: UUID?
    private var email: String?

    private struct CachedProfile: Codable {
        var displayName: String?
        var avatarURL: String?
        var avatarRevision: Int? = nil
    }

    private var cacheKey: String {
        "profile_\(userId?.uuidString ?? "anonymous")"
    }

    init(supabase: SupabaseClient) {
        self.supabase = supabase
        repository = ProfileRepository(supabase: supabase)
    }

    var entryProfile: OwnEntryProfile? {
        guard hasLoadedIdentity, let userId else { return nil }
        let fallback = "Member " + userId.uuidString.lowercased().prefix(6)
        return OwnEntryProfile(userID: userId, person: .init(
            name: displayName ?? fallback, avatar_path: avatarReference, person_id: userId, avatar_revision: avatarRevision
        ))
    }

    func configure(userId: UUID, email: String?) {
        self.email = email
        guard self.userId != userId else { return }
        self.userId = userId
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode(CachedProfile.self, from: data) {
            displayName = cached.displayName
            avatarReference = cached.avatarURL
            avatarRevision = cached.avatarRevision
            hasLoadedIdentity = true
        } else {
            displayName = nil
            avatarReference = nil
            avatarRevision = nil
            hasLoadedIdentity = false
        }
        Task { await refresh() }
    }

    /// Pulls current truth from the server; silent on failure (the cached
    /// copy keeps rendering, next open retries).
    @discardableResult
    func refresh() async -> Bool {
        guard let userId, userId == supabase.auth.currentSession?.user.id else { return false }
        let session = LocalStore.writeGeneration
        let generation = editGeneration
        do {
            let profile = try await repository.fetchProfile(userId: userId)
            guard self.userId == userId, generation == editGeneration, !Task.isCancelled,
                  session == LocalStore.writeGeneration, userId == supabase.auth.currentSession?.user.id else { return false }
            let fetched = ProfileAvatarSource(path: profile?.avatar_url, revision: profile?.avatar_revision)
            // A confirmed row can explicitly lose its avatar. Do not merge
            // absence with the fallback projection used by historical entries.
            if let old = avatarRevision, let new = fetched.revision, new < old { return false }
            let avatar = fetched
            displayName = profile?.display_name
            avatarReference = avatar.path
            avatarRevision = avatar.revision
            hasLoadedIdentity = true
            persistCache()
            return true
        } catch {
            // Existing author rows may still render their known fallback.
            // Only the return value can establish fresh eligibility.
            if session == LocalStore.writeGeneration, self.userId == userId,
               supabase.auth.currentSession?.user.id == userId { hasLoadedIdentity = true }
            return false
        }
    }

    /// One staged avatar decision, applied together with the name on save.
    enum AvatarEdit {
        case keep
        case replace(UIImage)
        case remove
    }

    /// Persists the Account page's staged change set as a single upsert:
    /// upload first when a new photo is staged, then one row write, then
    /// best-effort cleanup of the replaced object. Published state changes
    /// only after the server accepts, so a failure leaves the store (and the
    /// caller's staged edits) exactly as they were.
    func applyEdits(displayName rawName: String, avatarEdit: AvatarEdit,
                    isCurrent: () -> Bool = { true }) async -> Bool {
        guard !Task.isCancelled, isCurrent() else { return false }
        guard let userId, userId == supabase.auth.currentSession?.user.id else { return false }
        let session = LocalStore.writeGeneration
        let generation = editGeneration
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let newName = trimmed.isEmpty ? nil : String(trimmed.prefix(50))
        let previousReference = avatarReference

        var newReference = previousReference
        var uploadedKey: String?
        do {
            switch avatarEdit {
            case .keep:
                break
            case .replace(let image):
                uploadedKey = try await repository.uploadAvatar(image, userId: userId)
                newReference = uploadedKey
            case .remove:
                newReference = nil
            }

            guard self.userId == userId, session == LocalStore.writeGeneration, generation == editGeneration,
                  userId == supabase.auth.currentSession?.user.id, !Task.isCancelled, isCurrent() else {
                throw CancellationError()
            }
            let saved = try await repository.upsertProfile(Profile(
                id: userId,
                email: email,
                display_name: newName,
                avatar_url: newReference
            ))

            guard self.userId == userId, session == LocalStore.writeGeneration, generation == editGeneration,
                  userId == supabase.auth.currentSession?.user.id else { return false }
            editGeneration += 1
            displayName = saved.display_name
            avatarReference = saved.avatar_url
            avatarRevision = saved.avatar_revision
            hasLoadedIdentity = true
            persistCache()

            // The old object is unreferenced now (replaced or removed).
            if case .keep = avatarEdit { } else if let previousReference {
                await repository.deleteAvatarObject(reference: previousReference)
            }
            return true
        } catch {
            // A lost response may follow a successful upsert. Confirm the
            // object is still unused before attempting same-account cleanup.
            if let uploadedKey {
                await Task { @MainActor in
                    guard self.userId == userId, session == LocalStore.writeGeneration,
                          userId == supabase.auth.currentSession?.user.id else { return }
                    do {
                        let current = try await repository.fetchProfile(userId: userId)
                        guard current?.avatar_url != uploadedKey, self.userId == userId,
                              session == LocalStore.writeGeneration,
                              userId == supabase.auth.currentSession?.user.id else { return }
                        await repository.deleteAvatarObject(reference: uploadedKey)
                    } catch { return }
                }.value
            }
            return false
        }
    }

    private func persistCache() {
        let cached = CachedProfile(
            displayName: displayName,
            avatarURL: avatarReference,
            avatarRevision: avatarRevision
        )
        if let data = try? JSONEncoder().encode(cached) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }
}

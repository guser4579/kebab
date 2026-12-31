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
/// Per-user keying follows the recent-activity/search stores: the cache stays
/// for that account's return after sign-out, and is purged on account
/// deletion (AuthViewModel.deleteAccount).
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
            let avatar = avatarRevision == nil ? fetched :
                ProfileAvatarSource(path: avatarReference, revision: avatarRevision).preferring(fetched)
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
    func applyEdits(displayName rawName: String, avatarEdit: AvatarEdit) async -> Bool {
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
                  userId == supabase.auth.currentSession?.user.id else { return false }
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
            // If the upload landed but the row write failed, the fresh object
            // is unreferenced — clean it up so retries don't accumulate.
            if let uploadedKey {
                await repository.deleteAvatarObject(reference: uploadedKey)
            }
            return false
        }
    }

    private func persistCache() {
        if let userId, let name = displayName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            FirstExperience(owner: userId).retireIdentity()
        }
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

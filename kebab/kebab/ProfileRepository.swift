//
//  ProfileRepository.swift
//  kebab
//

import Foundation
import UIKit
import Supabase

/// The signed-in user's optional profile row. `email` mirrors the auth
/// email into the profiles table on upsert; `display_name` and `avatar_url`
/// are the only user-editable fields (V1 — no handle, no username).
struct Profile: Codable, Equatable {
    let id: UUID
    var email: String?
    var display_name: String?
    var avatar_url: String?
    var avatar_revision: Int? = nil

    // Manual encoding so nil fields serialize as explicit JSON nulls —
    // synthesized Codable omits nil keys, which would make an upsert unable
    // to clear a name or remove an avatar.
    enum CodingKeys: String, CodingKey {
        case id, email, display_name, avatar_url, avatar_revision
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(email, forKey: .email)
        try container.encode(display_name, forKey: .display_name)
        try container.encode(avatar_url, forKey: .avatar_url)
    }
}

/// Profiles store avatar references in the same bucket as journal photos.
final class ProfileRepository {

    private let supabase: SupabaseClient

    init(supabase: SupabaseClient) {
        self.supabase = supabase
    }

    func fetchProfile(userId: UUID) async throws -> Profile? {
        let rows: [Profile] = try await supabase
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    /// The profiles table has no signup trigger — the row is created lazily
    /// by the first profile edit, so writes are always upserts.
    func upsertProfile(_ profile: Profile) async throws -> Profile {
        try await supabase
            .from("profiles")
            .upsert(profile, onConflict: "id")
            .select()
            .single()
            .execute()
            .value
    }

    /// Avatars are small; 512pt is retina-crisp at every size the app renders
    /// (96pt page avatar, 64pt menu card) without storing a full photo.
    func uploadAvatar(_ image: UIImage, userId: UUID) async throws -> String {
        let data = try AttachmentStorage.jpegData(
            from: image,
            maxDimension: 512,
            quality: 0.82
        )
        let path = "\(userId.uuidString.lowercased())/avatar-\(UUID().uuidString.lowercased()).jpg"
        _ = try await supabase.storage
            .from(AttachmentStorage.imagesBucket)
            .upload(path, data: data, options: FileOptions(contentType: "image/jpeg"))
        return path
    }

    /// Best-effort cleanup after a successful profile change or a failed upload adoption.
    func deleteAvatarObject(reference: String) async {
        guard let object = AttachmentStorage(supabase: supabase).imageObject(reference) else { return }
        object.evict()
        do {
            let removed = try await supabase.storage
                .from(AttachmentStorage.imagesBucket)
                .remove(paths: [object.path])
            if removed.isEmpty {
                print("Avatar cleanup removed 0/1 object(s) — check the entry-images select+delete policies on storage.objects")
            }
        } catch {
            print("Avatar cleanup failed:", error.localizedDescription)
        }
    }
}

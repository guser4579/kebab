import Foundation
import Combine
import Supabase
#if DEBUG
import Darwin
#endif

#if DEBUG
/// Short-lived launch input for an explicitly enabled production QA session.
/// The raw values live only long enough to call GoTrue's normal OTP verifier.
struct MultiplayerQABootstrapCredentials {
    static let emailEnvironmentKey = "KEBAB_MULTIPLAYER_QA_EMAIL"
    static let otpEnvironmentKey = "KEBAB_MULTIPLAYER_QA_OTP"

    let email: String
    let otp: String

    init?(environment: [String: String]) {
        guard let rawEmail = environment[Self.emailEnvironmentKey],
              let rawOTP = environment[Self.otpEnvironmentKey]
        else { return nil }

        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = email.split(separator: "@", omittingEmptySubsequences: false)
        guard rawEmail == email,
              components.count == 2,
              !components[0].isEmpty,
              components[1].lowercased() == "kebab.example",
              !email.contains(where: \Character.isWhitespace),
              rawOTP.count == 6,
              rawOTP.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }

        self.email = email
        otp = rawOTP
    }

    /// Remove both values from the process environment before validating or
    /// sending either one. Invalid and partially supplied input is consumed too.
    static func consumeProcessEnvironment() -> Self? {
        let environment = ProcessInfo.processInfo.environment
        unsetenv(emailEnvironmentKey)
        unsetenv(otpEnvironmentKey)
        return Self(environment: environment)
    }
}
#endif

@MainActor
final class AuthViewModel: ObservableObject {

    @Published var email: String = ""
    @Published var code: String = ""
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    private(set) var firstConfirmation = false
    @Published var isAuthenticated: Bool = false
    /// `true` after the first `checkSession()` finishes (success or failure).
    @Published private(set) var hasResolvedInitialSession: Bool = false
    @Published var codeSent: Bool = false
    let draftPhotos = ComposerPhotoDraft()
    @Published private(set) var currentUserId: UUID? {
        didSet {
            draftPhotos.configure(owner: currentUserId)
            if let currentUserId { ActivityPushDelivery.shared.activateBadge(viewer: currentUserId) }
        }
    }
    @Published var currentUserEmail: String?

    private let supabase: SupabaseClient
    private let accountRetirementMutationID = UUID()
#if DEBUG
    private var didAttemptMultiplayerQABootstrap = false
#endif
    /// Lifetime subscription to auth events; a definitive `.signedOut`
    /// mid-session (revoked/rotated refresh token, sign-out from another
    /// device) must land on the login screen, never a zombie session whose
    /// every request silently fails.
    private var authEventsTask: Task<Void, Never>?

    init(supabase: SupabaseClient) {
        self.supabase = supabase
        if let cached = supabase.auth.currentSession, !cached.isExpired {
            // The SDK's session getter accepts this same unexpired local
            // session without a request. Skip a separate launch frame.
            applySession(cached)
            hasResolvedInitialSession = true
        } else {
            Task { await checkSession() }
        }
        authEventsTask = Task { [weak self] in
            for await (event, _) in supabase.auth.authStateChanges {
                // `.initialSession` is checkSession's job (it carries the
                // offline fallback); only a definitive sign-out routes here.
                if event == .signedOut, supabase.auth.currentSession == nil {
                    self?.handleSessionEnded()
                }
            }
        }
    }

    deinit {
        authEventsTask?.cancel()
    }

    private func applySession(_ session: Session) {
        currentUserId = session.user.id
        currentUserEmail = session.user.email
        isAuthenticated = true
        LatencyDiagnostics.mark(.authReady, since: LatencyDiagnostics.launchStart)
    }

    func checkSession() async {
        let initialOwner = currentUserId
        defer { hasResolvedInitialSession = true }
        do {
            let session = try await supabase.auth.session
            guard supabase.auth.currentSession?.user.id == session.user.id else { return }
            applySession(session)
        } catch let error where error.isTransportFailure {
            guard currentUserId == initialOwner else { return }
            // Offline durability: a transport failure (no signal, token refresh
            // unreachable) must NOT present the login screen when a locally
            // stored session exists — the cached feed should appear and tokens
            // refresh whenever connectivity returns.
            if let localSession = supabase.auth.currentSession {
                applySession(localSession)
                LatencyDiagnostics.mark(.authOffline, since: LatencyDiagnostics.launchStart)
            } else {
                handleSessionEnded()
            }
        } catch {
            guard currentUserId == initialOwner else { return }
            // The server answered and rejected the stored session (revoked or
            // rotated refresh token). Falling back to the local copy here
            // would open a zombie session — purge and present login instead.
            handleSessionEnded()
        }
    }

    /// One definitive end-of-session path, whatever triggered it (explicit
    /// sign-out, revoked token at launch, `.signedOut` mid-session). Purges
    /// every on-device store that holds one account's private content —
    /// feed/collection snapshots and the search corpus (LocalStore), the
    /// offline outbox, composer drafts, and the image byte caches (disk +
    /// memory + URLCache) — so nothing composed or cached under one account
    /// can surface in, or sync into, the next. LocalStore.removeAll wipes the
    /// whole cache directory, so the per-user-keyed history files
    /// (recentActivity_/searchHistory_/searchCorpus_) go too — they are
    /// rebuilt from the server on the account's return.
    private func handleSessionEnded() {
        firstConfirmation = false
        if let owner = currentUserId, let saved = InvitationVault.pending, saved.belongs(to: owner) {
            InvitationVault.clearPending()
        }
        LocalStore.removeAll()
        if let owner = currentUserId { OutboxStore().purge(owner: owner) }
        // Scheduled reminder deliveries belong to the account that set them:
        // cancel every pending/delivered request so nothing from one session
        // can fire (or deep-link) into the next. The durable records survive
        // server-side and re-schedule when that account signs back in.
        ReminderStore.cancelAllDeliveryForSessionEnd()
        ActivityPushDelivery.shared.clearSession()
        if let owner = currentUserId?.uuidString {
            UserDefaults.standard.removeObject(forKey: "profile_" + owner)
            UserDefaults.standard.removeObject(forKey: "composer.draft.feed." + owner)
            UserDefaults.standard.removeObject(forKey: "composer.draft.feed." + owner + ".collection")
            ComposerReplyDraft.clear(owner: owner)
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("composer.attachment-order.\(owner).") || key.hasPrefix("composer.edit.\(owner).") {
                UserDefaults.standard.removeObject(forKey: key)
            }
            UserDefaults.standard.removeObject(forKey: "composer.draft.feed.link." + owner)
        }
        UserDefaults.standard.removeObject(forKey: "composer.draft.feed")
        UserDefaults.standard.removeObject(forKey: "composer.draft.feed.link")
        JournalImageObject.cancelPendingLoads()
        ImageLoadFailures.reset()
        ImageDiskCache.removeAll()
        ImageCache.shared.removeAllObjects()
        FileCache.shared.removeAll()
        URLCache.shared.removeAllCachedResponses()
        isAuthenticated = false
        currentUserId = nil
        currentUserEmail = nil
    }

    func sendOTP() async {
        guard !email.isEmpty else {
            errorMessage = "Enter your email"
            return
        }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            try await supabase.auth.signInWithOTP(email: email)
            codeSent = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func verifyOTP() async {
        guard !isLoading, !isAuthenticated else { return }
        guard !code.isEmpty, code.count == 6 else {
            errorMessage = "Enter the 6-digit code"
            return
        }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            try await supabase.auth.verifyOTP(
                email: email,
                token: code,
                type: .email
            )
            let session = try await supabase.auth.session
            guard supabase.auth.currentSession?.user.id == session.user.id else { return }
            firstConfirmation = FirstExperience(owner: session.user.id).isFirstConfirmation(
                confirmed: session.user.emailConfirmedAt, signedIn: session.user.lastSignInAt)
            currentUserId = session.user.id
            codeSent = false
            code = ""
            currentUserEmail = email
            isAuthenticated = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

#if DEBUG
    /// Establishes a real, server-verified session for a synthetic production
    /// QA user. Callers must independently prove both hosted QA launch flags
    /// and the exact production backend before enabling this path.
    func bootstrapMultiplayerQAIfNeeded(hostedProductionQAEnabled: Bool) async {
        guard hostedProductionQAEnabled,
              hasResolvedInitialSession,
              !didAttemptMultiplayerQABootstrap
        else { return }
        didAttemptMultiplayerQABootstrap = true

        // Consume even when a session already exists so launch credentials do
        // not linger in the app process after this one permitted attempt.
        guard let credentials = MultiplayerQABootstrapCredentials.consumeProcessEnvironment(),
              !isAuthenticated,
              supabase.auth.currentSession == nil,
              !isLoading
        else { return }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            try await supabase.auth.verifyOTP(
                email: credentials.email,
                token: credentials.otp,
                // Admin `generate_link` produces a mail-suppressed magic-link
                // OTP for an existing synthetic user.
                type: .magiclink
            )
            let session = try await supabase.auth.session
            guard supabase.auth.currentSession?.user.id == session.user.id,
                  session.user.email?.lowercased() == credentials.email.lowercased()
            else {
                try? await supabase.auth.signOut()
                handleSessionEnded()
                errorMessage = "Synthetic QA sign-in failed. Generate a fresh one-time code."
                return
            }

            currentUserId = session.user.id
            currentUserEmail = session.user.email
            codeSent = false
            code = ""
            isAuthenticated = true
        } catch {
            errorMessage = "Synthetic QA sign-in failed. Generate a fresh one-time code."
        }
    }
#endif

    func signOut() async {
        let owner = currentUserId
        // Clear before awaiting APNs registration or network sign-out.
        await ActivityPushDelivery.shared.clearSession().value
        guard currentUserId == owner else { return }
        await ActivityPushDelivery.shared.unregister(supabase: supabase)
        guard currentUserId == owner else { return }
        do {
            try await supabase.auth.signOut()
        } catch { }
        guard currentUserId == owner else { return }
        // The `.signedOut` event usually lands first; running the shared
        // path again is idempotent and covers a failed network revoke.
        handleSessionEnded()
    }

    /// Permanently deletes the account, then tears down local state. Unlike
    /// sign-out, the per-user keyed stores are purged too — this account can
    /// never return. Server failures leave the local state available for a
    /// retry. Hosted account retirement can resume after an interrupted request.
    ///
    /// Order matters for privacy. The `delete_account` RPC only deletes
    /// `storage.objects` metadata rows, which leaves the actual image BYTES in
    /// the public bucket — anyone still holding a stored URL could keep
    /// fetching them. So we first physically delete the user's uploaded images
    /// through the Storage API (which removes the bytes), while the session is
    /// still valid, and only then run the account teardown. If the image purge
    /// fails we abort BEFORE deleting the account, so we never reach the state
    /// "account gone, images still reachable."
    func deleteAccount() async throws {
        guard let uid = currentUserId else {
            throw NSError(
                domain: "Kebab.DeleteAccount",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "You're signed out. Sign in again to delete your account."]
            )
        }

        // 1. Remove media under the owner's folders while Storage access is available.
        try await purgeUserStorageObjects(userId: uid)

        // 2. Server-side teardown: entries, collections, memberships, any
        //    straggler storage metadata rows, profile, and the auth user.
        guard let session = supabase.auth.currentSession, session.user.id == uid else { throw CancellationError() }
        if MultiplayerFeatureFlag.usesHostedBackend {
            do {
                try await supabase.functions.invoke(
                    "multiplayer-media/account-deletion",
                    options: .init(query: [URLQueryItem(name: "mutation_id", value: accountRetirementMutationID.uuidString)])
                )
            } catch let retirementError {
                do {
                    _ = try await supabase.auth.user(jwt: session.accessToken)
                    throw retirementError
                } catch let error as AuthError where error.errorCode == .userNotFound {
                    // GoTrue can finish retirement before the response reaches this device.
                } catch {
                    throw retirementError
                }
            }
        } else {
            try await supabase.rpc("delete_account").execute()
        }

        FirstExperience(owner: uid).remove()
        UserDefaults.standard.removeObject(forKey: "profile_" + uid.uuidString)
        guard currentUserId == uid, supabase.auth.currentSession?.user.id == uid else { return }
        try? await supabase.auth.signOut()
        guard currentUserId == uid else { return }
        handleSessionEnded()
    }

    /// Combine entry and avatar references with Storage's inventory of the owner's
    /// folders. An interrupted upload can leave an object without a database reference.
    private func purgeUserStorageObjects(userId uid: UUID) async throws {
        struct AttachmentsRow: Decodable { let attachments: [EntryAttachment]? }
        struct AvatarRow: Decodable { let avatar_url: String? }

        var paths: Set<String> = []
        var filePaths: Set<String> = []

        // Stored attachments across all of the user's entries (RLS scopes the
        // select to user_id = auth.uid(), so this is the user's own content).
        let owner = uid.uuidString.lowercased()
        var offset = 0
        let pageSize = 1000
        while true {
            let rows: [AttachmentsRow] = try await supabase
                .from("entries")
                .select("attachments")
                .eq("user_id", value: uid)
                .order("id", ascending: true)
                .range(from: offset, to: offset + pageSize - 1)
                .execute()
                .value
            guard !rows.isEmpty else { break }
            let owned = AttachmentStorage.objectPaths(for: rows.flatMap { $0.attachments ?? [] },
                                                      storageURL: supabase.storage.configuration.url, owner: owner)
            paths.formUnion(owned.images)
            filePaths.formUnion(owned.files)
            offset += rows.count
        }

        // The current avatar object (avatars share the entry-images bucket).
        let profileRows: [AvatarRow] = try await supabase
            .from("profiles")
            .select("avatar_url")
            .eq("id", value: uid)
            .limit(1)
            .execute()
            .value
        if let avatar = profileRows.first?.avatar_url,
           let path = AttachmentStorage(supabase: supabase).imageObject(avatar)?.path {
            paths.insert(path)
        }

        let buckets = [(AttachmentStorage.imagesBucket, paths), (AttachmentStorage.filesBucket, filePaths)]
        // Include the original casing of historical references as well as both upload conventions.
        var folders: Set<String> = [owner, uid.uuidString]
        for (_, references) in buckets {
            folders.formUnion(references.compactMap { Self.ownerFolder(for: $0, userId: uid) })
        }

        var targets: [String: Set<String>] = [:]
        for (bucket, references) in buckets {
            let owned = references.filter { Self.ownerFolder(for: $0, userId: uid) != nil }
            let listed = try await listedObjects(in: folders, bucket: bucket)
            let paths = owned.union(listed)
            targets[bucket] = paths
            try await removeForPurge(paths, from: bucket, owner: uid)
        }

        // Re-list both inventories after all removal batches. This also catches objects
        // that appeared during cleanup and were absent from the initial inventory.
        for (bucket, targeted) in targets {
            let remaining = try await listedObjects(in: folders, bucket: bucket)
            guard remaining.isEmpty else {
                let survivors = Self.stillPresent(targeted: targeted, presentInBucket: remaining)
                print("Account storage purge: \(survivors.count) targeted and \(remaining.count - survivors.count) newly listed object(s) remain")
                throw NSError(
                    domain: "Kebab.DeleteAccount",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey:
                        "Couldn’t remove your uploaded files, so your account wasn’t deleted. Please try again."]
                )
            }
        }
    }

    /// Entry references use a single filename beneath the owner's UUID. The folder
    /// spelling is part of the storage key, including for legacy uppercase UUIDs.
    nonisolated static func ownerFolder(for reference: String, userId: UUID) -> String? {
        let parts = reference.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) == userId,
              !parts[1].isEmpty, parts[1] != ".", parts[1] != ".." else { return nil }
        return String(parts[0])
    }

    private func removeForPurge(_ paths: Set<String>, from bucket: String, owner: UUID) async throws {
        let all = Array(paths)
        for start in stride(from: 0, to: all.count, by: 100) {
            guard supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
            let batch = Array(all[start..<min(start + 100, all.count)])
            do {
                _ = try await supabase.storage.from(bucket).remove(paths: batch)
            } catch {
                // A retry may already have removed these objects. The final listing decides.
                print("Account storage purge: could not confirm removal of a batch of \(batch.count)")
            }
        }
    }

    /// Storage lists direct children. A folder has a nil id; descend only from
    /// owner roots and preserve the case of every returned object key.
    private func listedObjects(in roots: Set<String>, bucket: String) async throws -> Set<String> {
        var folders = Array(roots)
        var objects: Set<String> = []
        while let folder = folders.popLast() {
            var offset = 0
            while true {
                let page = try await supabase.storage.from(bucket).list(
                    path: folder,
                    options: SearchOptions(limit: 100, offset: offset, sortBy: SortBy(column: "name", order: "asc"))
                )
                guard !page.isEmpty else { break }
                for child in page {
                    guard !child.name.isEmpty, child.name != ".", child.name != "..",
                          !child.name.contains("/") else { throw URLError(.cannotParseResponse) }
                    let path = "\(folder)/\(child.name)"
                    if child.id == nil {
                        folders.append(path)
                    } else {
                        objects.insert(path)
                    }
                }
                offset += page.count
            }
        }
        return objects
    }

    /// Of the remaining objects, which were in the original removal batch?
    /// Anything targeted but absent has been successfully purged — whether by
    /// this attempt or an earlier one — and must not block teardown.
    nonisolated static func stillPresent(
        targeted: Set<String>,
        presentInBucket: Set<String>
    ) -> Set<String> {
        targeted.intersection(presentInBucket)
    }

    func resetFlow() {
        codeSent = false
        code = ""
        errorMessage = nil
    }
}

private extension Error {
    /// True for connectivity-level failures (offline, DNS, timeouts) — the
    /// cases where a stored session should be trusted until the server can
    /// actually be asked. Anything else from the auth endpoint is a real
    /// answer, not a bad connection.
    var isTransportFailure: Bool {
        (self as NSError).domain == NSURLErrorDomain
    }
}

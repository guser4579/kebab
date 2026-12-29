import Supabase
import SwiftUI
import UIKit

struct EntryInvitationView: View {
    let invitation: PendingInvitation
    let userID: UUID
    let repository: MultiplayerRepository
    let authorizeArrival: (UUID) async -> Bool
    let onResolved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var statusFocused: Bool
    @ScaledMetric(relativeTo: .subheadline) private var avatarDiameter: CGFloat = 40
    @State private var preview: InvitationPreview?
    @State private var avatar: UIImage?
    @State private var failed = false
    @State private var accepting = false
    @State private var queued = false

    var body: some View {
        ScrollView {
            EntryPartialSheet(title: "Invitation", onDismiss: deferInvitation) {
                VStack(spacing: Style.Spacing.x4) {
                    if let preview, preview.state == .pending, let name = preview.inviter {
                        inviter(name)
                        VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                            Text("Private entry")
                                .font(Style.Typography.body().weight(.medium))
                                .accessibilityAddTraits(.isHeader)
                            Text("Accept to read the entry and join the conversation.")
                                .font(Style.Typography.body())
                                .foregroundStyle(Style.Color.secondary)
                        }
                        .padding(Style.Spacing.x4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, Style.Layout.entryContentPadding)
                        EntryPartialSheetPrimary(title: accepting ? "Accepting…" : "Accept", disabled: accepting || failed) {
                            Task { await accept() }
                        }
                        .accessibilityIdentifier("invitation-accept")
                    } else if preview == nil && !failed {
                        ProgressView("Opening invitation…")
                            .frame(maxWidth: .infinity)
                    }
                    if failed || (preview != nil && preview?.state != .pending) {
                        Text(message)
                            .font(Style.Typography.body())
                            .foregroundStyle(Style.Color.primaryText)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .accessibilityFocused($statusFocused)
                            .accessibilityIdentifier("invitation-status")
                    }
                    if failed {
                        EntryPartialSheetPrimary(title: "Try Again", disabled: accepting) {
                            Task { queued ? await accept() : await load() }
                        }
                    }
                    if preview?.state == .pending || preview == nil || failed {
                        Button("Not Now", action: deferInvitation)
                            .frame(minHeight: 44)
                            .disabled(accepting)
                            .accessibilityIdentifier("invitation-not-now")
                    } else {
                        EntryPartialSheetPrimary(title: "Done", action: finish)
                    }
                }
                .padding(.top, Style.Spacing.x4)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
                .foregroundStyle(Style.Color.primaryText)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(accepting)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            queued = InvitationVault.pending?.id == invitation.id &&
                InvitationVault.pending?.acceptingUser == userID
            if queued { await accept() }
            else { await load() }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
                if queued && failed && !accepting { await accept() }
            }
        }
    }

    private var message: String {
        if failed {
            return queued ? "Your acceptance is saved. Try again when you’re connected."
                : "Couldn’t open this invitation. Try again."
        }
        switch preview?.state {
        case .expired: return "This invitation has expired."
        case .revoked: return "This invitation was revoked."
        case .accepted: return "This invitation has already been accepted."
        default: return "This invitation is unavailable."
        }
    }

    private func inviter(_ name: String) -> some View {
        HStack(spacing: Style.Spacing.x3) {
            ZStack {
                Circle().fill(Style.Color.composerBackground)
                if let avatar { Image(uiImage: avatar).resizable().scaledToFill() }
                else {
                    Text(String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased())
                        .font(Style.Typography.meta())
                }
            }
            .frame(width: min(avatarDiameter, 52), height: min(avatarDiameter, 52))
            .clipShape(Circle())
            .accessibilityHidden(true)
            Text("\(name) invited you")
                .font(Style.Typography.body().weight(.medium))
                .accessibilityIdentifier("invitation-inviter")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    private func load() async {
        failed = false
        guard let proof = invitation.proof else {
            preview = InvitationPreview(state: .unavailable, inviter: nil, has_avatar: nil, entry_id: nil)
            return
        }
        do {
            let result = try await repository.previewInvitation(proof)
            guard !Task.isCancelled else { return }
            preview = result
            if result.state == .accepted { await arrive(using: proof) }
            if result.has_avatar == true,
               let bytes = try? await repository.invitationAvatar(proof),
               !Task.isCancelled {
                avatar = ImageDecode.downsampled(bytes, maxPixel: 160)
            }
        } catch {
            if !Task.isCancelled { failed = true; statusFocused = true }
        }
    }

    private func accept() async {
        guard !accepting, let proof = invitation.proof,
              repository.supabase.auth.currentSession?.user.id == userID else { return }
        var request = invitation
        request.acceptingUser = userID
        guard InvitationVault.save(request) else { failed = true; return }
        queued = true
        await arrive(using: proof)
    }

    private func arrive(using proof: InvitationProof) async {
        guard !accepting, repository.supabase.auth.currentSession?.user.id == userID else { return }
        accepting = true
        failed = false
        defer { accepting = false }
        do {
            let result = try await repository.acceptInvitation(invitation, proof: proof)
            guard !Task.isCancelled, repository.supabase.auth.currentSession?.user.id == userID else { return }
            if result.state == .accepted, let entryID = result.entry_id {
                guard await authorizeArrival(entryID) else { failed = true; return }
                finish()
            } else {
                preview = result
                avatar = nil
                queued = false
                if InvitationVault.pending?.id == invitation.id { InvitationVault.clearPending() }
                statusFocused = true
            }
        } catch {
            if !Task.isCancelled { failed = true; statusFocused = true }
        }
    }

    private func deferInvitation() {
        if var saved = InvitationVault.pending, saved.id == invitation.id {
            saved.deferred = true
            InvitationVault.save(saved)
        }
        dismiss()
    }

    private func finish() {
        if InvitationVault.pending?.id == invitation.id { InvitationVault.clearPending() }
        onResolved()
        dismiss()
    }
}

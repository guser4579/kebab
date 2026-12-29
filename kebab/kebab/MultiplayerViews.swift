import SwiftUI
import Supabase
import UniformTypeIdentifiers

struct MultiplayerShareView: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    let onDismiss: () -> Void
    @State private var enteringEmail = false
    @State private var email = ""
    @State private var busy = false
    @State private var error: String?
    @StateObject private var toast = TransientNoticeCenter()

    var body: some View {
        VStack(spacing: Style.Spacing.x3) {
            if let message = toast.message {
                SuccessToast(text: message)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityIdentifier("share-success-toast")
            }
            EntryPartialSheet(title: "Share entry", onDismiss: onDismiss) {
                VStack(spacing: 0) {
                    if enteringEmail {
                        TextField("Recipient’s email", text: $email)
                            .font(Style.Typography.body())
                            .foregroundStyle(Style.Color.primaryText)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.emailAddress)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 16)
                            .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .disabled(busy)
                            .onChange(of: email) {
                                error = nil
                            }
                        EntryPartialSheetPrimary(
                            title: busy ? "Sharing…" : "Share",
                            disabled: busy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) { Task { await share() } }
                        .padding(.top, Style.Spacing.x4)
                        EntryPartialSheetBack { enteringEmail = false; error = nil }
                            .disabled(busy)
                            .padding(.top, Style.Spacing.base)
                    } else {
                        EntryPartialSheetRow(title: "Share by email", action: {
                            enteringEmail = true
                            error = nil
                        }) { Icon("email") } trailing: { EmptyView() }
                        .disabled(busy)
                        EntryPartialSheetRow(title: "Copy Link", action: {
                            Task { await copyLink() }
                        }) { Icon("link-02") } trailing: { EmptyView() }
                        .disabled(busy)
                    }
                    if let error {
                        Text(error)
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.destructive)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .padding(.top, Style.Spacing.x2)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            }
        }
    }

    private func share() async {
        await send(email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private func copyLink() async {
        await send(email: nil)
    }

    private func send(email address: String?) async {
        guard !busy, let repository = feedViewModel.multiplayer,
              let owner = feedViewModel.currentUserId,
              repository.supabase.auth.currentSession?.user.id == owner else { return }
        busy = true
        error = nil
        defer { busy = false }

        let key = "\(owner).\(entry.id).reusable-invitation"
        var draft = InvitationVault.read(ReusableInvitationDraft.self, key: key) ?? ReusableInvitationDraft()
        if !draft.isCurrent { draft = ReusableInvitationDraft() }
        guard InvitationVault.write(draft, key: key) else {
            error = "Couldn’t save this invitation. Try again."
            return
        }
        do {
            if draft.expiresAt == nil {
                draft.expiresAt = try await repository.createInvitation(entryID: entry.id, operation: draft.operation)
                InvitationVault.write(draft, key: key)
            }
            guard repository.supabase.auth.currentSession?.user.id == owner else { return }
            if let address {
                let deliveryKey = "\(key).delivery"
                let saved = InvitationVault.read(InvitationOperation.self, key: deliveryKey)
                let delivery: InvitationOperation
                if let saved, saved.email == address, saved.token == draft.operation.token,
                   Date().timeIntervalSince(saved.startedAt) < 20 * 3600 {
                    delivery = saved
                } else {
                    delivery = InvitationOperation(email: address, token: draft.operation.token)
                }
                guard InvitationVault.write(delivery, key: deliveryKey) else {
                    error = "Couldn’t save this invitation. Try again."
                    return
                }
                try await repository.sendInvitation(entryID: entry.id, operation: delivery)
                guard repository.supabase.auth.currentSession?.user.id == owner else { return }
                InvitationVault.clear(deliveryKey)
                enteringEmail = false
                email = ""
                toast.show("Invitation sent", announce: true)
            } else {
                let url = draft.operation.link.url
                UIPasteboard.general.setItems([[UTType.url.identifier: url]], options: [.localOnly: true])
                toast.show("Link copied", announce: true)
            }
            await feedViewModel.refreshSharedEntry(entry.id)
        } catch {
            if !Task.isCancelled {
                if case FunctionsError.httpError(400, _) = error, address != nil {
                    self.error = "Check the email address and try again."
                } else {
                    self.error = address == nil ? "Couldn’t create a link. Try again." : "Couldn’t send the invitation. Try again."
                }
            }
        }
    }
}

struct SharedEntryLinkView: View {
    let link: SharedEntryLink
    let repository: MultiplayerRepository
    let open: (UUID) -> Void
    let onDismiss: () -> Void
    @State private var state: SharedEntryLinkResolution.State?
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        EntryPartialSheet(title: "Shared entry", onDismiss: onDismiss) {
            VStack(spacing: Style.Spacing.x3) {
                Text(message)
                    .font(Style.Typography.body())
                    .foregroundStyle(Style.Color.primaryText)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                if state == .locked || failed || state == .requested {
                    EntryPartialSheetPrimary(
                        title: failed || state == .requested ? "Check access" : "Request access",
                        disabled: busy
                    ) { Task { await resolve(request: state == .locked && !failed) } }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
        }
        .task { await resolve() }
    }

    private var message: String {
        if failed { return "Couldn’t check access. Try again." }
        switch state {
        case .locked: return "The author can grant you access to this entry."
        case .requested: return "Access requested. You’ll see the entry in All if the author approves."
        case .denied: return "The author declined this request."
        case .unavailable: return "This link is unavailable."
        case .available, nil: return "Checking access…"
        }
    }

    private func resolve(request: Bool = false) async {
        guard !busy else { return }
        busy = true
        failed = false
        defer { busy = false }
        do {
            let result = try await (request ? repository.requestLink(link) : repository.resolveLink(link))
            guard !Task.isCancelled else { return }
            state = result.state
            if result.state == .available, let id = result.entry_id {
                open(id)
            }
        } catch {
            failed = !Task.isCancelled
        }
    }
}

struct MultiplayerActivityView: View {
    private enum LoadState {
        case loading, ready, failed
    }

    let repository: MultiplayerRepository
    var refreshRevision: Int = 0
    let open: (UUID) async -> Void
    var onRead: () async -> Void = {}
    var openInvitation: (PendingInvitation) -> Void = { _ in }
    @State private var savedInvitation: PendingInvitation?
    @Environment(\.dismiss) private var dismiss
    @State private var linkRequests: [SharedEntryLinkRequest] = []
    @State private var rows: [MultiplayerActivity] = []
    @State private var readDuringVisit: Set<UUID> = []
    @State private var isOpeningEntry = false
    @State private var accessRequests: [MultiplayerAccessRequest] = []
    @State private var requestDecisions: [UUID: (approve: Bool, mutationID: UUID)] = [:]
    @State private var resolvingRequest: UUID?
    @State private var requestError: String?
    @State private var loadState = LoadState.loading
    @State private var refreshID = UUID()

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Activity Center").font(Style.Typography.face(16, .medium))
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                }
            }
            .padding(.horizontal, Style.Spacing.x4)
            Rectangle().fill(Style.Color.separator).frame(height: 1)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let savedInvitation {
                        Button("Open saved invitation") { openInvitation(savedInvitation) }
                            .frame(minHeight: 44)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                    }
                    if rows.isEmpty && accessRequests.isEmpty && linkRequests.isEmpty && savedInvitation == nil {
                        emptyStatus
                    }
                    if let requestError {
                        Text(requestError)
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.destructive)
                            .padding(Style.Layout.entryContentPadding)
                    }
                    ForEach(accessRequests) { request in
                        VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                            ProfileRail(person: .init(name: request.requester_name ?? "Member")) {
                                IdentityMetadata(person: .init(name: request.requester_name ?? "Member"),
                                                 metadata: Style.Timestamp.absolute(for: request.created_at))
                            }
                            Text("Requested access to a private reference").font(Style.Typography.body())
                            Button("Open private entry") { Task { await open(request.target_entry_id) } }
                            HStack {
                                Button("Decline") { Task { await resolve(request, approve: false) } }
                                    .buttonStyle(.bordered)
                                Button("Approve") { Task { await resolve(request, approve: true) } }
                                    .buttonStyle(.borderedProminent)
                            }
                            .disabled(resolvingRequest != nil)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Style.Layout.entryContentPadding)
                        Rectangle().fill(Style.Color.separator).frame(height: 1)
                    }
                    ForEach(linkRequests) { request in
                        VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                            ProfileRail(person: .init(name: request.requester_name)) {
                                IdentityMetadata(person: .init(name: request.requester_name),
                                                 metadata: Style.Timestamp.absolute(for: request.created_at))
                            }
                            Text("Requested access to a shared link").font(Style.Typography.body())
                            Button("Open entry") { Task { await open(request.entry_id) } }
                            HStack {
                                Button("Decline") { Task { await decide(request, approve: false) } }
                                    .buttonStyle(.bordered)
                                Button("Approve") { Task { await decide(request, approve: true) } }
                                    .buttonStyle(.borderedProminent)
                            }
                            .disabled(resolvingRequest != nil)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Style.Layout.entryContentPadding)
                        Rectangle().fill(Style.Color.separator).frame(height: 1)
                    }
                    ForEach(rows) { row in
                        let isRead = row.read_at != nil || readDuringVisit.contains(row.id)
                        Button {
                            Task { await openActivity(row, isRead: isRead) }
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(isRead ? .clear : Style.Color.linkAccent)
                                    .frame(width: 7, height: 7)
                                ProfileRail(person: row.actor ?? .init(name: "Kebab")) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        IdentityMetadata(person: row.actor ?? .init(name: "Kebab"),
                                                         metadata: Style.Timestamp.absolute(for: row.created_at))
                                        Text(row.title(viewer: repository.supabase.auth.currentSession?.user.id))
                                            .font(Style.Typography.body())
                                    }
                                }
                                Spacer()
                            }
                            .padding(Style.Layout.entryContentPadding)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("multiplayer-activity-row")
                        .accessibilityValue(isRead ? "Read" : "Unread")
                        Rectangle().fill(Style.Color.separator).frame(height: 1)
                    }
                }
            }
            .refreshable { await refresh() }
        }
        .background(Style.Color.background.ignoresSafeArea())
        .foregroundStyle(Style.Color.primaryText)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: refreshRevision) { await refresh() }
    }

    private func openActivity(_ row: MultiplayerActivity, isRead: Bool) async {
        guard !isOpeningEntry else { return }
        isOpeningEntry = true
        if let id = row.entry_id { await open(id) }
        isOpeningEntry = false
        guard !isRead else { return }
        do {
            try await repository.markRead(row.id)
            readDuringVisit.insert(row.id)
            await onRead()
        } catch {
            // Keep the persisted unread state if the read receipt failed.
        }
    }

    private var emptyStatus: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.base) {
            switch loadState {
            case .loading:
                HStack(spacing: Style.Spacing.x2) {
                    ProgressView().accessibilityHidden(true)
                    Text("Loading activity…")
                }
            case .ready:
                Text("No sharing activity yet")
            case .failed:
                Text("Couldn’t load activity")
                Button {
                    loadState = .loading
                    Task { await refresh() }
                } label: {
                    Text("Retry")
                        .foregroundStyle(Style.Color.linkAccent)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retry loading activity")
            }
        }
        .font(Style.Typography.body())
        .foregroundStyle(Style.Color.secondary)
        .padding(Style.Layout.entryContentPadding)
    }

    private func refresh() async {
        guard let viewer = repository.supabase.auth.currentSession?.user.id else { return }
        let request = UUID()
        refreshID = request
        func isCurrent() -> Bool {
            !Task.isCancelled && refreshID == request &&
                repository.supabase.auth.currentSession?.user.id == viewer
        }
        async let incoming = try? repository.incomingAccessRequests()
        async let incomingLinks = try? repository.incomingLinkRequests()
        let local = InvitationVault.pending
        savedInvitation = local?.acceptingUser == nil || local?.acceptingUser == viewer ? local : nil
        let activity = try? await repository.activity()
        guard isCurrent() else { return }
        if let activity { rows = activity }
        loadState = activity == nil ? .failed : .ready
        if let requests = await incoming, isCurrent() {
            accessRequests = requests
        }
        if let requests = await incomingLinks, isCurrent() {
            linkRequests = requests
        }
    }

    private func decide(_ request: SharedEntryLinkRequest, approve: Bool) async {
        guard resolvingRequest == nil else { return }
        resolvingRequest = request.id
        requestError = nil
        defer { resolvingRequest = nil }
        do {
            try await repository.decideLinkRequest(request.id, approve: approve)
            linkRequests.removeAll { $0.id == request.id }
        } catch {
            requestError = "Couldn’t resolve the request. Pull to refresh or retry."
        }
        await refresh()
        await onRead()
    }

    private func resolve(_ request: MultiplayerAccessRequest, approve: Bool) async {
        guard resolvingRequest == nil else { return }
        let decision = requestDecisions[request.id]
        let mutationID = decision?.approve == approve ? decision?.mutationID ?? UUID() : UUID()
        requestDecisions[request.id] = (approve, mutationID)
        resolvingRequest = request.id
        requestError = nil
        defer { resolvingRequest = nil }
        do {
            try await repository.resolveAccessRequest(request.id, approve: approve, mutationID: mutationID)
            accessRequests.removeAll { $0.id == request.id }
            requestDecisions.removeValue(forKey: request.id)
        } catch {
            requestError = "Couldn’t resolve the request. Pull to refresh or retry."
        }
        await refresh()
    }
}

struct MultiplayerTombstoneLabel: View {
    let entry: Entry
    let repository: MultiplayerRepository?
    let title: String
    @State private var author: String?

    var body: some View {
        Text(author.map { "\(title) by \($0)" } ?? title)
            .task(id: entry.id) {
                author = nil
                let name = try? await repository?.attribution(entry.id)?.deleted_by
                if !Task.isCancelled { author = name }
            }
    }
}

struct MultiplayerReferencesView: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    @EnvironmentObject private var notices: TransientNoticeCenter
    @State private var rows: [MultiplayerReference] = []
    @State private var requested: Set<UUID> = []
    @State private var requestIDs: [UUID: UUID] = [:]
    @State private var destination: Entry?

    var body: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.x3) {
            ForEach(entry.isTombstone ? [] : rows) { row in
                HStack {
                    Label("Kebab reference", systemImage: row.target_entry_id == nil ? "lock" : "link")
                    Spacer()
                    if let target = row.target_entry_id {
                        Button("Open") {
                            Task {
                                destination = await feedViewModel.fetchEntry(id: target)
                                if destination == nil { notices.show("That entry is unavailable") }
                            }
                        }
                    } else {
                        Button(requested.contains(row.id) ? "Requested" : "Request access") {
                            Task { await request(row.id) }
                        }
                        .disabled(requested.contains(row.id))
                    }
                }
                .padding(.vertical, Style.Spacing.x2)
            }
        }
        .font(Style.Typography.meta())
        .foregroundStyle(Style.Color.secondary)
        .padding(.horizontal, Style.Layout.entryContentPadding)
        .task(id: entry.revision) {
            rows = (try? await feedViewModel.multiplayer?.references(sourceID: entry.id)) ?? []
        }
        .navigationDestination(isPresented: Binding(
            get: { destination != nil }, set: { if !$0 { destination = nil } }
        )) {
            if let destination {
                if let parent = destination.parent_id, let root = destination.root_id, parent != destination.id {
                    CommentDetailView(comment: destination, rootId: root, feedViewModel: feedViewModel)
                } else {
                    EntryDetailView(entry: destination, feedViewModel: feedViewModel)
                }
            }
        }
    }

    private func request(_ id: UUID) async {
        let mutation = requestIDs[id] ?? UUID()
        requestIDs[id] = mutation
        do {
            try await feedViewModel.multiplayer?.requestAccess(id, mutationID: mutation)
            requested.insert(id)
        } catch {
            notices.show("Couldn’t request access")
        }
    }
}

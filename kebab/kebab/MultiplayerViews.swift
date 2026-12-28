import SwiftUI
import Supabase

struct MultiplayerShareView: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    let onDismiss: () -> Void
    @State private var enteringEmail = false
    @State private var email = ""
    @State private var onboardingLink = MultiplayerLink.make()
    @State private var mutationID = UUID()
    @State private var busy = false
    @State private var notice: String?
    @State private var error: String?
    @State private var hasActiveLink = false
    @State private var linkOperation = 0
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
                                mutationID = UUID()
                                onboardingLink = .make()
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
                            notice = nil
                            error = nil
                        }) { Icon("email") } trailing: { EmptyView() }
                        .disabled(busy)
                        EntryPartialSheetDivider()
                        EntryPartialSheetRow(title: "Copy Link", action: {
                            Task { await copyLink() }
                        }) { Icon("link-02") } trailing: { EmptyView() }
                        .disabled(busy)
                        if hasActiveLink {
                            EntryPartialSheetDivider()
                            EntryPartialSheetRow(title: "Revoke link", action: {
                                Task { await revokeLink() }
                            }) { Icon("close") } trailing: { EmptyView() }
                            .disabled(busy)
                        }
                    }
                    if let message = error ?? notice {
                        Text(message)
                            .font(Style.Typography.meta())
                            .foregroundStyle(error == nil ? Style.Color.secondary : Style.Color.destructive)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .padding(.top, Style.Spacing.x2)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            }
        }
        .task(id: entry.id) {
            let operation = linkOperation
            let active = try? await feedViewModel.multiplayer?.hasEntryLink(entry.id)
            if !Task.isCancelled, operation == linkOperation { hasActiveLink = active ?? false }
        }
    }

    private func share() async {
        guard !busy, let repository = feedViewModel.multiplayer else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let receipt = try await repository.share(entryID: entry.id, email: email, link: onboardingLink, mutationID: mutationID)
            await feedViewModel.refreshSharedEntry(entry.id)
            enteringEmail = false
            notice = receipt.outcome == .shared
                ? "This entry is in their All feed and Activity Center."
                : "Ask them to sign up for Kebab. They can request access from a copied link."
        } catch {
            self.error = (error as? PostgrestError)?.code == "22023"
                ? "Check the email. Share a visible entry with text or a Kebab reference."
                : "Couldn’t share this entry. Try again."
        }
    }

    private func copyLink() async {
        guard !busy, let repository = feedViewModel.multiplayer else { return }
        busy = true
        linkOperation += 1
        error = nil
        notice = nil
        defer { busy = false }
        if let link = try? await repository.copyLink(entry.id) {
            UIPasteboard.general.url = link.url
            hasActiveLink = true
            toast.show("Link copied", announce: true)
        } else {
            error = "Couldn’t copy a link. Try again."
        }
    }

    private func revokeLink() async {
        guard !busy, hasActiveLink, let repository = feedViewModel.multiplayer else { return }
        busy = true
        linkOperation += 1
        hasActiveLink = false
        error = nil
        notice = nil
        defer { busy = false }
        do {
            try await repository.revokeLink(entry.id)
            toast.show("Link revoked", announce: true)
        } catch {
            hasActiveLink = (try? await repository.hasEntryLink(entry.id)) ?? true
            self.error = "Couldn’t revoke the link. Try again."
        }
    }
}

struct SharedEntryLinkView: View {
    let link: SharedEntryLink
    let repository: MultiplayerRepository
    let open: (UUID) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var state: SharedEntryLinkResolution.State?
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        EntryPartialSheet(title: "Shared entry", onDismiss: { dismiss() }) {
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
                await open(id)
                dismiss()
            }
        } catch {
            failed = !Task.isCancelled
        }
    }
}

struct MultiplayerActivityView: View {
    let repository: MultiplayerRepository
    var refreshRevision: Int = 0
    let open: (UUID) async -> Void
    var onRead: () async -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var linkRequests: [SharedEntryLinkRequest] = []
    @State private var rows: [MultiplayerActivity] = []
    @State private var accessRequests: [MultiplayerAccessRequest] = []
    @State private var requestDecisions: [UUID: (approve: Bool, mutationID: UUID)] = [:]
    @State private var resolvingRequest: UUID?
    @State private var requestError: String?
    @State private var status = "Loading activity…"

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
                    if rows.isEmpty && accessRequests.isEmpty && linkRequests.isEmpty {
                        Text(status).foregroundStyle(Style.Color.secondary)
                            .padding(Style.Layout.entryContentPadding)
                    }
                    if let requestError {
                        Text(requestError)
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.destructive)
                            .padding(Style.Layout.entryContentPadding)
                    }
                    ForEach(accessRequests) { request in
                        VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                            IdentityLine(person: .init(name: request.requester_name ?? "Member"),
                                         metadata: Style.Timestamp.absolute(for: request.created_at), repository: repository)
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
                            IdentityLine(person: .init(name: request.requester_name),
                                         metadata: Style.Timestamp.absolute(for: request.created_at), repository: repository)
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
                        Button {
                            Task {
                                try? await repository.markRead(row.id)
                                await onRead()
                                if let id = row.entry_id { await open(id) }
                                await refresh()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(row.read_at == nil ? Style.Color.linkAccent : .clear)
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 4) {
                                    if let actor = row.actor {
                                        IdentityLine(person: actor, metadata: Style.Timestamp.absolute(for: row.created_at), repository: repository)
                                    } else {
                                        Text(Style.Timestamp.absolute(for: row.created_at))
                                            .font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                                    }
                                    Text(row.title).font(Style.Typography.body())
                                }
                                Spacer()
                                if row.entry_id != nil { Image(systemName: "chevron.right") }
                            }
                            .padding(Style.Layout.entryContentPadding)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(row.read_at == nil ? "Unread" : "Read")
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

    private func refresh() async {
        async let incoming = try? repository.incomingAccessRequests()
        async let incomingLinks = try? repository.incomingLinkRequests()
        do {
            rows = try await repository.activity()
            status = "No sharing activity yet"
        } catch {
            guard !Task.isCancelled else { return }
            status = "Couldn’t load activity. Pull to retry."
        }
        if let requests = await incoming, !Task.isCancelled {
            accessRequests = requests
        }
        if let requests = await incomingLinks, !Task.isCancelled {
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

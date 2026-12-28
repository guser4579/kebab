import SwiftUI
import Supabase

struct MultiplayerShareView: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var result: MultiplayerShareReceipt.Outcome?
    @State private var link = MultiplayerLink.make()
    @State private var mutationID = UUID()
    @State private var isSharing = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.x4) {
            SheetGrabber().frame(maxWidth: .infinity)
            Text("Share entry").font(Style.Typography.face(16, .medium))
                .frame(maxWidth: .infinity)
            if result == .shared {
                Text("This entry is in their All feed and Activity Center.")
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
            } else if result == .onboarding {
                if MultiplayerFeatureFlag.usesHostedBackend {
                    Text("Ask them to sign up for Kebab with this email, then share the entry again.")
                    Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
                } else {
                    Text("Send this link so they can open the entry after signing up with this email.")
                    ShareLink(item: link.url) {
                        Label("Send onboarding link", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                TextField("Recipient’s email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.emailAddress)
                    .padding(12)
                    .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 12))
                    .disabled(isSharing)
                    .onChange(of: email) {
                        mutationID = UUID()
                        link = .make()
                        error = nil
                    }
                Button(isSharing ? "Sharing…" : "Share") { Task { await share() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSharing || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let error {
                Text(error).font(Style.Typography.meta()).foregroundStyle(Style.Color.destructive)
            }
            Spacer(minLength: 0)
        }
        .font(Style.Typography.body())
        .foregroundStyle(Style.Color.primaryText)
        .padding(Style.Layout.entryContentPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Style.Color.background)
    }

    private func share() async {
        guard !isSharing, let repository = feedViewModel.multiplayer else { return }
        isSharing = true
        defer { isSharing = false }
        do {
            let receipt = try await repository.share(entryID: entry.id, email: email, link: link, mutationID: mutationID)
            await feedViewModel.refreshSharedEntry(entry.id)
            result = receipt.outcome
        } catch {
            self.error = (error as? PostgrestError)?.code == "22023"
                ? "Check the email. Share a visible entry with text or a Kebab reference."
                : "Couldn’t share this entry. Try again."
        }
    }
}

struct MultiplayerActivityView: View {
    let repository: MultiplayerRepository
    var refreshRevision: Int = 0
    let open: (UUID) async -> Void
    @Environment(\.dismiss) private var dismiss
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
                    if rows.isEmpty && accessRequests.isEmpty {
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
                            Text(request.requester_name.map { "\($0) requested access" } ?? "Private reference access requested")
                                .font(Style.Typography.body())
                            Text(Style.Timestamp.absolute(for: request.created_at))
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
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
                    ForEach(rows) { row in
                        Button {
                            Task {
                                try? await repository.markRead(row.id)
                                if let id = row.entry_id { await open(id) }
                                await refresh()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(row.read_at == nil ? Style.Color.linkAccent : .clear)
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.title).font(Style.Typography.body())
                                    Text(Style.Timestamp.absolute(for: row.created_at))
                                        .font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                                }
                                Spacer()
                                if row.entry_id != nil { Image(systemName: "chevron.right") }
                            }
                            .padding(Style.Layout.entryContentPadding)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
                let name = try? await repository?.tombstoneAuthor(entry.id)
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

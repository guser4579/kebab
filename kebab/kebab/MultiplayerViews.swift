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
    @EnvironmentObject private var notices: TransientNoticeCenter

    var body: some View {
        EntryPartialSheet(title: enteringEmail ? "Share by email" : nil, onDismiss: onDismiss) {
            VStack(spacing: 0) {
                if enteringEmail {
                    TextField("Recipient’s email", text: $email,
                              prompt: Text("Recipient’s email").foregroundStyle(Style.Color.tertiary))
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
                    EntryPartialSheetPrimary(
                        title: busy ? "Sharing…" : "Share",
                        disabled: busy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) { Task { await share() } }
                    .padding(.top, Style.Spacing.x4)
                    EntryPartialSheetBack { enteringEmail = false }
                        .disabled(busy)
                        .padding(.top, Style.Spacing.base)
                } else {
                    EntryPartialSheetRow(title: "Share by email", action: {
                        enteringEmail = true
                    }) { Icon("email") } trailing: { EmptyView() }
                    .disabled(busy)
                    EntryPartialSheetRow(title: "Copy Link", action: {
                        Task { await copyLink() }
                    }) { Icon("link-02") } trailing: { EmptyView() }
                    .disabled(busy)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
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
        defer { busy = false }

        let key = "\(owner).\(entry.id).reusable-invitation"
        var draft = InvitationVault.read(ReusableInvitationDraft.self, key: key) ?? ReusableInvitationDraft()
        if !draft.isCurrent { draft = ReusableInvitationDraft() }
        guard InvitationVault.write(draft, key: key) else {
            notices.show("Couldn’t save this invitation. Try again.", tone: .error)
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
                    notices.show("Couldn’t save this invitation. Try again.", tone: .error)
                    return
                }
                try await repository.sendInvitation(entryID: entry.id, operation: delivery)
                guard repository.supabase.auth.currentSession?.user.id == owner else { return }
                InvitationVault.clear(deliveryKey)
                enteringEmail = false
                email = ""
                notices.show("Invitation sent", tone: .success)
            } else {
                let url = draft.operation.link.url
                UIPasteboard.general.setItems([[UTType.url.identifier: url]], options: [.localOnly: true])
                notices.show("Link copied", tone: .success)
            }
            await feedViewModel.refreshSharedEntry(entry.id)
        } catch {
            guard !Task.isCancelled,
                  repository.supabase.auth.currentSession?.user.id == owner else { return }
            let message: String
            switch (error as? PostgrestError)?.code {
            case "K1181": message = "Reattach the older file or photo, then try sharing again."
            case "K1182": message = "An attachment is unavailable. Reattach it and try again."
            case "54000": message = "Sharing limit reached. Try again later."
            case "42501": message = "Only the owner can share this entry."
            default:
                if case FunctionsError.httpError(400, _) = error, address != nil {
                    message = "Check the email address and try again."
                } else {
                    message = address == nil ? "Couldn’t create a link. Try again." : "Couldn’t send the invitation. Try again."
                }
            }
            notices.show(message, tone: .error)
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
    let repository: MultiplayerRepository
    @ObservedObject var activity: ActivityCenterStore
    var refreshRevision: Int = 0
    let open: (UUID, Date?) async -> Bool
    var onRead: () async -> Void = {}
    var openInvitation: (PendingInvitation) -> Void = { _ in }
    @State private var savedInvitation: PendingInvitation?
    @Environment(\.dismiss) private var dismiss
    @State private var linkRequests: [SharedEntryLinkRequest] = []
    @State private var isOpeningEntry = false
    @State private var accessRequests: [MultiplayerAccessRequest] = []
    @State private var requestDecisions: [UUID: (approve: Bool, mutationID: UUID)] = [:]
    @State private var resolvingRequest: UUID?
    @State private var requestError: String?
    @State private var inboxRefreshTask: Task<Void, Never>?
    @State private var refreshedRevision: Int?
    @State private var requestsFailed = false
    @State private var scope = ActivityGroup.Scope.inbox
    @State private var expanded: Set<ActivityGroup.ID> = []
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var decision: MultiplayerActivity?
    @State private var showsDecision = false

    private var groups: [ActivityGroup] {
        ActivityGroup.groups(activity.rows, scope: scope, at: .now,
                             pendingRequests: Set(accessRequests.map(\.id)))
    }

    private var hasInboxContent: Bool {
        !groups.isEmpty || activity.canLoadEarlier ||
            (scope == .inbox && (!accessRequests.isEmpty || !linkRequests.isEmpty || savedInvitation != nil))
    }

    var body: some View {
        VStack(spacing: 0) {
            DetailHeaderBar(title: "Activity Center", onBack: { dismiss() })
            if !activity.lastDismissal.isEmpty { dismissalUndo }
            if !hasInboxContent { inboxStatus }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if hasInboxContent { inboxStatus }
                    if scope == .inbox { requests }
                    historyControls
                    LazyVStack(alignment: .leading, spacing: 0) {
                        activityGroups
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .scrollPosition($scrollPosition)
            .scrollBounceBehavior(hasInboxContent ? .always : .basedOnSize)
            .onChange(of: hasInboxContent) { hadContent, hasContent in
                // A first page has no previous row position to preserve.
                if !hadContent && hasContent { scrollPosition.scrollTo(edge: .top) }
            }
            .refreshable { await refresh() }
        }
        .ignoresSafeArea(edges: .top)
        .background(Style.Color.background.ignoresSafeArea())
        .foregroundStyle(Style.Color.primaryText)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: refreshRevision) {
            let followingSignal = refreshedRevision != nil && refreshedRevision != refreshRevision
            refreshedRevision = refreshRevision
            await refresh(followingSignal: followingSignal)
        }
        .navigationDestination(isPresented: $showsDecision) {
            if let decision { decisionDestination(decision) }
        }
    }

    @ViewBuilder private var requests: some View {
        if !accessRequests.isEmpty || !linkRequests.isEmpty { heading("Needs a decision") }
        ForEach(accessRequests) { request in
            VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                ProfileRail(person: .init(name: request.requester_name ?? "Member")) {
                    IdentityMetadata(person: .init(name: request.requester_name ?? "Member"),
                                     metadata: Style.Timestamp.absolute(for: request.created_at))
                }
                Text("Requested access to a private reference").font(Style.Typography.body())
                Button("Open private entry") { Task { _ = await open(request.target_entry_id, nil) } }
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
                Button("Open entry") { Task { _ = await open(request.entry_id, nil) } }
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
        if let savedInvitation {
            Button("Open saved invitation") { openInvitation(savedInvitation) }
                .frame(minHeight: 44)
                .padding(.horizontal, Style.Layout.entryContentPadding)
        }
    }

    @ViewBuilder private var activityGroups: some View {
        let currentGroups = groups
        let firstNew = currentGroups.first(where: \.unread)?.id
        let firstEarlier = currentGroups.first { !$0.unread }?.id
        ForEach(currentGroups) { group in
            VStack(alignment: .leading, spacing: 0) {
                if scope == .inbox && firstNew == group.id { heading("New") }
                if scope == .inbox && firstEarlier == group.id { heading("Earlier") }
                let row = group.latest
                let canExpand = group.rows.count > 1 && group.id.family != "reactions"
                HStack(spacing: 0) {
                    Button {
                        if !canExpand { Task { await openActivity(row, group: group.rows) } }
                        else if expanded.contains(group.id) { expanded.remove(group.id) }
                        else { expanded.insert(group.id) }
                    } label: {
                        activityLabel(row, title: groupTitle(group), unread: group.unread,
                                      disclosure: canExpand ? expanded.contains(group.id) : nil,
                                      additionalActors: additionalActors(in: group))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("multiplayer-activity-row")
                    .accessibilityValue(group.unread ? "Unread" : "Read")
                    .accessibilityHint(canExpand
                        ? (expanded.contains(group.id) ? "Collapses the updates" : "Shows the individual updates")
                        : (row.entry_id != nil ? "Opens the entry or reply" : "Shows the update status"))
                    rowActions(group.rows, identifier: "activity-group-actions-\(group.id.family)-\(group.id.source)")
                }
                if canExpand, expanded.contains(group.id) {
                    ForEach(group.rows) { item in
                        HStack(spacing: 0) {
                            Button {
                                Task { await openActivity(item) }
                            } label: {
                                activityLabel(item, title: item.title(viewer: repository.supabase.auth.currentSession?.user.id),
                                              unread: item.read_at == nil, indented: true)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("activity-group-item")
                            .accessibilityValue(item.read_at == nil ? "Unread" : "Read")
                            .accessibilityHint("Opens this update")
                            rowActions([item], identifier: "activity-item-actions-\(item.id)")
                        }
                    }
                }
                Rectangle().fill(Style.Color.separator).frame(height: 1)
            }
            .id(group.id)
        }
        if activity.canLoadEarlier {
            Button("Load earlier activity") { Task { await activity.refresh(loadMore: true) } }
                .frame(minHeight: 44)
                .padding(.horizontal, Style.Layout.entryContentPadding)
        }
    }

    private func activityLabel(_ row: MultiplayerActivity, title: String, unread: Bool,
                               indented: Bool = false, disclosure: Bool? = nil,
                               additionalActors: String? = nil) -> some View {
        HStack(alignment: .center, spacing: Style.Spacing.x2) {
            Circle().fill(unread ? Style.Color.linkAccent : .clear)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            ProfileRail(person: row.actor ?? .init(name: "Kebab"),
                        symbol: row.kind == "reminder_due" ? "clock-01" : nil) {
                VStack(alignment: .leading, spacing: Style.Spacing.base) {
                    IdentityMetadata(person: row.actor ?? .init(name: row.kind == "reminder_due" ? "Reminder" : "Kebab"),
                                     metadata: Style.Timestamp.absolute(for: row.created_at))
                    if row.kind == "reminder_due" {
                        let payload = ReminderNotificationContent.Payload(note: row.reminder_note, preview: row.root_label)
                        Text(payload.primary)
                            .font(Style.Typography.body())
                            .lineLimit(4)
                        if let preview = payload.secondary {
                            Text(preview)
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
                                .lineLimit(2)
                        }
                    } else {
                        HStack(spacing: Style.Spacing.x2) {
                            Text(title).font(Style.Typography.body())
                            if let disclosure {
                                Image(systemName: disclosure ? "chevron.up" : "chevron.down")
                                    .font(Style.Typography.meta())
                                    .foregroundStyle(Style.Color.secondary)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    if let additionalActors {
                        Text(additionalActors)
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.secondary)
                    }
                    if row.kind != "reminder_due", let label = row.root_label {
                        Text(label)
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.secondary)
                            .lineLimit(2)
                    }
                    if scope == .snoozed, let until = row.snoozed_until {
                        Text("Until \(Style.Timestamp.absolute(for: until))")
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Style.Spacing.x3)
        .padding(.leading, Style.Layout.entryContentPadding + (indented ? Style.Spacing.x4 : 0))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func groupTitle(_ group: ActivityGroup) -> String {
        if group.id.family == "reactions", group.rows.count > 1 {
            var seen = Set<String>()
            let emojis = group.rows.compactMap(\.emoji).filter { seen.insert($0).inserted }
            let preview = emojis.prefix(3).joined(separator: " ")
            let target = group.latest.is_reply == true ? "comment" : "entry"
            return "\(group.rows.count) reactions to your \(target) \(preview)"
        }
        if group.rows.count == 1 { return group.latest.title(viewer: repository.supabase.auth.currentSession?.user.id) }
        if group.id.family == "replies" { return "\(group.rows.count) replies on a shared entry" }
        return "\(group.rows.count) sharing updates"
    }

    private func additionalActors(in group: ActivityGroup) -> String? {
        var seen = Set([group.latest.actor?.name].compactMap { $0 })
        let names = group.rows.dropFirst().compactMap(\.actor?.name).filter { seen.insert($0).inserted }
        guard !names.isEmpty else { return nil }
        let visible = names.prefix(2).joined(separator: ", ")
        return names.count > 2 ? "Also from \(visible) and others" : "Also from \(visible)"
    }

    private func rowActions(_ rows: [MultiplayerActivity], identifier: String) -> some View {
        Menu {
            if scope != .dismissed && rows.contains(where: { $0.read_at == nil }) {
                Button("Mark read", systemImage: "checkmark") { apply(.read, rows: rows) }
            }
            switch scope {
            case .inbox:
                Button("Snooze until tomorrow", systemImage: "clock") { apply(.snooze, rows: rows) }
                Button("Dismiss", systemImage: "xmark") { apply(.dismiss, rows: rows) }
            case .snoozed:
                Button("Unsnooze", systemImage: "clock.arrow.circlepath") { apply(.unsnooze, rows: rows) }
                Button("Dismiss", systemImage: "xmark") { apply(.dismiss, rows: rows) }
            case .dismissed:
                Button("Restore", systemImage: "arrow.uturn.backward") { apply(.restore, rows: rows) }
            }
        } label: {
            EntryMoreGlyph()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Activity actions")
        .accessibilityIdentifier(identifier)
        .padding(.trailing, Style.Spacing.x2)
    }

    private func apply(_ action: ActivityChange.Action, rows: [MultiplayerActivity]) {
        let ids = rows.map(\.id)
        guard activity.enqueue(action, ids: ids) else { return }
        Task { await saveActivityChanges() }
    }

    private func saveActivityChanges() async {
        await activity.sync()
        await onRead()
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(Style.Typography.meta().weight(.semibold))
            .foregroundStyle(Style.Color.secondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x3)
    }

    @ViewBuilder private var historyControls: some View {
        if scope != .inbox {
            Button("Show inbox") { scope = .inbox; scrollPosition.scrollTo(edge: .top) }
                .frame(minHeight: 44)
                .padding(.horizontal, Style.Layout.entryContentPadding)
            heading(scope == .snoozed ? "Snoozed" : "Dismissed")
        } else {
            HStack(spacing: Style.Spacing.x4) {
                if activity.rows.contains(where: { ActivityGroup.Scope.snoozed.contains($0, at: .now) }) {
                    Button("Snoozed") { scope = .snoozed; scrollPosition.scrollTo(edge: .top) }.frame(minHeight: 44)
                }
                if activity.rows.contains(where: { $0.dismissed_at != nil }) {
                    Button("Dismissed") { scope = .dismissed; scrollPosition.scrollTo(edge: .top) }.frame(minHeight: 44)
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
        }
    }

    private func openActivity(_ row: MultiplayerActivity, group: [MultiplayerActivity]? = nil) async {
        guard !isOpeningEntry else { return }
        isOpeningEntry = true
        defer { isOpeningEntry = false }
        if let id = row.entry_id {
            guard await open(id, row.kind == "reminder_due" ? row.created_at : nil) else { return }
        } else {
            guard row.kind.hasPrefix("access_") else {
                requestError = "That update is no longer available."
                return
            }
            decision = row
            showsDecision = true
        }
        let unread = (group ?? [row]).filter { $0.read_at == nil }
        if !unread.isEmpty { apply(.read, rows: unread) }
    }

    private func decisionDestination(_ row: MultiplayerActivity) -> some View {
        ActivityDecisionDetail(title: row.title(viewer: repository.supabase.auth.currentSession?.user.id), date: row.created_at)
    }

    private var inboxStatus: some View {
        let isEmpty = groups.isEmpty && !activity.canLoadEarlier && accessRequests.isEmpty &&
            linkRequests.isEmpty && savedInvitation == nil
        let failed = activity.state == .failed || requestsFailed
        let showsStatus = requestError != nil || activity.actionError != nil || failed ||
            activity.state == .initialLoading || activity.state == .refreshing || isEmpty || !activity.pending.isEmpty
        return VStack(alignment: .leading, spacing: Style.Spacing.base) {
            if let error = requestError ?? activity.actionError { Text(error) }
            if failed {
                Text(activity.rows.isEmpty ? "Couldn’t load activity" : "Showing last synced activity")
                Button("Retry") { Task { await refresh(retrying: true) } }
                    .frame(minHeight: 44)
                    .foregroundStyle(Style.Color.linkAccent)
                    .accessibilityLabel("Retry loading activity")
            } else {
                switch activity.state {
                case .initialLoading:
                    ProgressView("Loading activity…")
                case .refreshing:
                    ProgressView(groups.isEmpty ? "Loading activity…" : "Refreshing activity…")
                case .confirmedEmpty, .loaded:
                    if isEmpty { Text(scope == .inbox ? "No activity yet" : "No activity in this view") }
                case .failed:
                    EmptyView()
                }
            }
            if !activity.pending.isEmpty {
                Text("Activity changes will sync when connected.")
            }
        }
        .font(Style.Typography.meta())
        .foregroundStyle(Style.Color.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Style.Layout.entryContentPadding)
        .padding(.vertical, showsStatus ? Style.Layout.entryContentPadding : 0)
    }

    private var dismissalUndo: some View {
        HStack(spacing: Style.Spacing.x2) {
            Text("Activity dismissed")
                .foregroundStyle(Style.Color.secondary)
            Spacer()
            Button("Undo") {
                if activity.enqueue(.restore, ids: activity.lastDismissal) {
                    Task { await saveActivityChanges() }
                }
            }
            .foregroundStyle(Style.Color.linkAccent)
            .frame(minWidth: 44, minHeight: 44)
        }
        .font(Style.Typography.meta())
        .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    private func refresh(followingSignal: Bool = false, retrying: Bool = false) async {
        async let page: Void = activity.refresh(followingSignal: followingSignal, retrying: retrying)
        if let inboxRefreshTask {
            await inboxRefreshTask.value
        } else {
            let task = Task { await refreshRequests() }
            inboxRefreshTask = task
            await task.value
            inboxRefreshTask = nil
        }
        await page
        await saveActivityChanges()
    }

    private func refreshRequests() async {
        guard let viewer = repository.supabase.auth.currentSession?.user.id else { return }
        async let incoming = try? repository.incomingAccessRequests()
        async let incomingLinks = try? repository.incomingLinkRequests()
        let local = InvitationVault.pending
        savedInvitation = local?.acceptingUser == nil || local?.acceptingUser == viewer ? local : nil
        let requests = await incoming
        let links = await incomingLinks
        guard repository.supabase.auth.currentSession?.user.id == viewer else { return }
        requestsFailed = requests == nil || links == nil
        if let requests { accessRequests = requests }
        if let links { linkRequests = links }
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

private struct ActivityDecisionDetail: View {
    let title: String
    let date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailHeaderBar(title: "Access decision", onBack: { dismiss() })
            VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                Text(title).font(Style.Typography.body())
                Text(Style.Timestamp.absolute(for: date))
                    .font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
            }
            .padding(Style.Layout.entryContentPadding)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Style.Color.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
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

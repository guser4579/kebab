import SwiftUI

/// A deterministic, explicitly mock-only vertical slice. This view is never
/// selected unless both multiplayer_v1 and multiplayer_demo are enabled in a
/// Debug build, so exercising it cannot mutate the production-wired client.
struct MultiplayerDemoView: View {
    private enum Section: String, CaseIterable, Identifiable {
        case all = "All"
        case activity = "Activity"
        var id: String { rawValue }
    }

    @StateObject private var store: MultiplayerStore
    @State private var section: Section = .all
    @State private var inviteLink: MultiplayerInviteLink?
    @State private var inviteAccepted = false

    init() {
        let client = DemoMultiplayerClient()
        _store = StateObject(wrappedValue: MultiplayerStore(
            client: client,
            currentUserID: MultiplayerDemoIdentity.userA,
            demoClient: client
        ))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                demoBanner
                participantPicker
                connectionRow
                sectionPicker

                Group {
                    switch section {
                    case .all: allFeed
                    case .activity: activityInbox
                    }
                }
            }
            .background(Style.Color.background.ignoresSafeArea())
            .navigationTitle("kebab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        inviteLink = nil
                        inviteAccepted = false
                        Task { await store.resetDemo() }
                    }
                    .font(Style.Typography.meta())
                }
            }
        }
        .tint(Style.Color.linkAccent)
        .task { await store.start() }
        .onOpenURL { url in Task { await store.handle(url: url) } }
    }

    private var demoBanner: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "person.2.fill").accessibilityHidden(true)
            Text("Multiplayer v1 lab")
                .font(Style.Typography.face(14, .semibold))
            Spacer()
            Text("MOCK ONLY")
                .font(Style.Typography.face(11, .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Style.Color.separator, in: Capsule())
        }
        .foregroundStyle(Style.Color.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Style.Color.composerBackground)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Multiplayer version 1 mock demo")
    }

    private var participantPicker: some View {
        Picker("Demo participant", selection: Binding(
            get: { store.currentUserID },
            set: { userID in Task { await store.switchDemoUser(to: userID) } }
        )) {
            Text("Avery · owner").tag(MultiplayerDemoIdentity.userA)
            Text("Blake · invitee").tag(MultiplayerDemoIdentity.userB)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var connectionRow: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(store.isOnline ? Style.Color.successForeground : Style.Color.resurface)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(store.isOnline ? "Online" : "Offline · replies stay on this device")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
            Spacer()
            Toggle("Network", isOn: Binding(
                get: { store.isOnline },
                set: { online in Task { await store.setOnline(online) } }
            ))
            .labelsHidden()
            .accessibilityLabel("Demo network connection")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var sectionPicker: some View {
        Picker("Workspace", selection: $section) {
            ForEach(Section.allCases) { item in
                if item == .activity, store.unreadCount > 0 {
                    Text("Activity \(store.unreadCount)").tag(item)
                } else {
                    Text(item.rawValue).tag(item)
                }
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var allFeed: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if store.currentUserID == MultiplayerDemoIdentity.userB,
                   let inviteLink,
                   !inviteAccepted {
                    inviteCard(inviteLink)
                }

                if store.feedEntries.isEmpty {
                    emptyFeed
                } else {
                    ForEach(store.feedEntries) { entry in feedCard(entry) }
                }

                if !store.pendingReplies.isEmpty { pendingSummary }
                if let error = store.lastError { errorCard(error) }
            }
            .padding(16)
        }
        .refreshable { await store.refresh() }
    }

    private var emptyFeed: some View {
        VStack(spacing: 12) {
            Image(systemName: store.currentUserID == MultiplayerDemoIdentity.userB
                  ? "tray" : "bubble.left.and.bubble.right")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Style.Color.secondary)
            Text(store.currentUserID == MultiplayerDemoIdentity.userB
                 ? "Accept Avery’s invitation to bring the shared thought into All."
                 : "The fixture is resetting.")
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private func inviteCard(_ invite: MultiplayerInviteLink) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Avery shared a thought", systemImage: "person.crop.circle.badge.plus")
                .font(Style.Typography.face(16, .semibold))
                .foregroundStyle(Style.Color.primaryText)
            Text("The link is opaque and expires. It reveals no entry text before acceptance.")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
            Button("Accept invitation") {
                Task {
                    if await store.acceptInvite(token: invite.opaqueToken) {
                        inviteAccepted = true
                    }
                }
            }
            .buttonStyle(DemoPrimaryButtonStyle())
        }
        .demoCard()
    }

    private func feedCard(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                MultiplayerDemoThreadView(store: store, rootEntryID: entry.id)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(displayName(for: entry.user_id))
                            .font(Style.Typography.face(14, .semibold))
                        Spacer()
                        if entry.share_context_id != nil {
                            Label("Shared", systemImage: "person.2")
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
                        } else {
                            Text("Private")
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
                        }
                    }
                    Text(entry.isTombstone ? "Entry deleted by \(displayName(for: entry.user_id))" : entry.content)
                        .font(Style.Typography.body())
                        .foregroundStyle(entry.isTombstone ? Style.Color.secondary : Style.Color.primaryText)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Label("\(entry.comment_count ?? 0)", systemImage: "bubble.left")
                        Spacer()
                        Text("Open thread")
                    }
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                }
            }
            .buttonStyle(.plain)

            if entry.id == MultiplayerDemoIdentity.rootEntry,
               store.currentUserID == MultiplayerDemoIdentity.userA,
               entry.share_context_id == nil {
                Button("Share with Blake") {
                    Task {
                        inviteLink = await store.share(
                            rootEntryID: entry.id,
                            recipientID: MultiplayerDemoIdentity.userB
                        )
                    }
                }
                .buttonStyle(DemoPrimaryButtonStyle())
                .accessibilityHint("Creates a seven-day one-recipient invitation")
            } else if entry.id == MultiplayerDemoIdentity.rootEntry,
                      store.currentUserID == MultiplayerDemoIdentity.userA,
                      let inviteLink {
                ShareLink(item: inviteLink.url) {
                    Label("Share invite link", systemImage: "square.and.arrow.up")
                        .font(Style.Typography.face(14, .semibold))
                }
                .accessibilityHint("Opens the standard share sheet")
            }

            if store.currentUserID == MultiplayerDemoIdentity.userB,
               let contextID = entry.share_context_id {
                Button("Hide from my All feed") {
                    Task { await store.hide(shareContextID: contextID, hidden: true) }
                }
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
            }
        }
        .demoCard()
    }

    private var pendingSummary: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
            Text("\(store.pendingReplies.count) reply queued locally. Reconnect to synchronize it exactly once.")
                .font(Style.Typography.meta())
            Spacer()
        }
        .foregroundStyle(Style.Color.secondary)
        .demoCard()
        .accessibilityElement(children: .combine)
    }

    private func errorCard(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.destructive)
            .frame(maxWidth: .infinity, alignment: .leading)
            .demoCard()
    }

    private var activityInbox: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if store.notifications.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bell").font(.system(size: 26, weight: .light))
                        Text("No activity for \(displayName(for: store.currentUserID)) yet.")
                            .font(Style.Typography.body())
                    }
                    .foregroundStyle(Style.Color.secondary)
                    .padding(.vertical, 64)
                } else {
                    ForEach(store.notifications) { notification in
                        notificationCard(notification)
                    }
                }
            }
            .padding(16)
        }
        .refreshable { await store.refresh() }
    }

    private func notificationCard(_ notification: MultiplayerNotification) -> some View {
        let event = store.snapshot.activityEvents.first { $0.id == notification.eventID }
        return Group {
            if let target = event?.targetEntryID {
                NavigationLink {
                    MultiplayerDemoThreadView(
                        store: store,
                        rootEntryID: MultiplayerDemoIdentity.rootEntry,
                        contextEntryID: target
                    )
                } label: {
                    notificationContent(notification, event: event)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture().onEnded {
                    Task { await store.markRead(notificationID: notification.id) }
                })
            } else {
                Button {
                    Task { await store.markRead(notificationID: notification.id) }
                } label: {
                    notificationContent(notification, event: event)
                }
                .buttonStyle(.plain)
            }
        }
        .demoCard()
    }

    private func notificationContent(
        _ notification: MultiplayerNotification,
        event: MultiplayerActivityEvent?
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(notification.isUnread ? Style.Color.linkAccent : Style.Color.separator)
                .frame(width: 8, height: 8)
                .padding(.top, 7)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(activityCopy(event))
                    .font(Style.Typography.face(15, notification.isUnread ? .semibold : .regular))
                    .foregroundStyle(Style.Color.primaryText)
                    .multilineTextAlignment(.leading)
                Text("No entry text or attachment metadata is stored in this notification.")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer()
            if event?.targetEntryID != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Style.Color.secondary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func activityCopy(_ event: MultiplayerActivityEvent?) -> String {
        guard let event else { return "Shared activity" }
        let actor = displayName(for: event.actorID)
        switch event.kind {
        case .entryShared: return "\(actor) shared a thought"
        case .inviteAccepted: return "\(actor) accepted the invitation"
        case .replyAdded: return "\(actor) added a reply"
        case .accessRequested: return "\(actor) requested access to a private reference"
        case .membershipRevoked: return "Sharing access changed"
        case .entryEdited: return "\(actor) edited a contribution"
        case .entryDeleted: return "\(actor) deleted a contribution"
        }
    }
}

private struct MultiplayerDemoThreadView: View {
    @ObservedObject var store: MultiplayerStore
    let rootEntryID: UUID
    var contextEntryID: UUID? = nil

    @State private var replyText = ""
    @State private var editingEntry: Entry?
    @State private var editText = ""
    @State private var requestedReference = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let thread = store.activeThread {
                        contribution(thread.root, isRoot: true).id(thread.root.id)
                        ForEach(thread.replies.sorted(by: entryOrder)) { reply in
                            contribution(reply, isRoot: false).id(reply.id)
                        }
                        ForEach(store.pendingReplies.filter { $0.rootID == rootEntryID }, id: \.entryID) { pending in
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Waiting to sync", systemImage: "clock")
                                    .font(Style.Typography.meta())
                                    .foregroundStyle(Style.Color.secondary)
                                Text(pending.content)
                                    .font(Style.Typography.body())
                                    .foregroundStyle(Style.Color.primaryText)
                            }
                            .demoCard()
                        }
                        lockedReferences
                    } else {
                        ProgressView("Loading thread")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 60)
                    }
                }
                .padding(16)
            }
            .onChange(of: store.activeThread) { _, _ in
                guard let contextEntryID else { return }
                withAnimation { proxy.scrollTo(contextEntryID, anchor: .center) }
            }
        }
        .background(Style.Color.background.ignoresSafeArea())
        .navigationTitle("Thread")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { replyComposer }
        .task { await store.loadThread(rootEntryID: rootEntryID) }
        .sheet(item: $editingEntry) { entry in editSheet(entry) }
    }

    private func contribution(_ entry: Entry, isRoot: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(displayName(for: entry.user_id))
                    .font(Style.Typography.face(14, .semibold))
                if isRoot {
                    Text("ROOT")
                        .font(Style.Typography.face(10, .semibold))
                        .foregroundStyle(Style.Color.secondary)
                }
                Spacer()
                if entry.user_id == store.currentUserID && !entry.isTombstone {
                    Menu {
                        Button("Edit") {
                            editText = entry.content
                            editingEntry = entry
                        }
                        Button("Delete", role: .destructive) {
                            Task { await store.delete(entryID: entry.id, expectedRevision: entry.revision) }
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Actions for your contribution")
                }
            }
            Text(entry.isTombstone ? "Entry deleted by \(displayName(for: entry.user_id))" : entry.content)
                .font(entry.isTombstone ? Style.Typography.meta() : Style.Typography.body())
                .foregroundStyle(entry.isTombstone ? Style.Color.secondary : Style.Color.primaryText)
                .italic(entry.isTombstone)
            if contextEntryID == entry.id {
                Label("Opened from activity", systemImage: "arrow.turn.down.right")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.linkAccent)
            }
        }
        .demoCard(highlighted: contextEntryID == entry.id)
    }

    @ViewBuilder
    private var lockedReferences: some View {
        ForEach(store.snapshot.references.filter { $0.sourceEntryID == rootEntryID }) { reference in
            VStack(alignment: .leading, spacing: 10) {
                Label("Private entry", systemImage: "lock.fill")
                    .font(Style.Typography.face(15, .semibold))
                Text("Its title, text, author, previews, and attachments stay hidden. The reference grants no access.")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                if reference.state == .locked {
                    Button(requestedReference ? "Access requested" : "Request access") {
                        Task {
                            await store.requestAccess(referenceID: reference.id)
                            requestedReference = true
                        }
                    }
                    .disabled(requestedReference)
                    .buttonStyle(DemoSecondaryButtonStyle())
                }
            }
            .demoCard()
        }
    }

    private var replyComposer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Add reply", text: $replyText, axis: .vertical)
                .font(Style.Typography.composerText())
                .lineLimit(1...5)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Style.Color.background, in: RoundedRectangle(cornerRadius: 18))
            Button {
                let trimmed = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, let root = store.activeThread?.root else { return }
                if store.queueReply(content: trimmed, parentID: root.id, rootID: root.id, depth: 1) != nil {
                    replyText = ""
                }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Style.Color.composerSendForeground)
                    .frame(width: 42, height: 42)
                    .background(Style.Color.composerSend, in: Circle())
            }
            .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            .accessibilityLabel(store.isOnline ? "Send reply" : "Queue reply offline")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func editSheet(_ entry: Entry) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Only \(displayName(for: entry.user_id)) can change this contribution. Saving uses revision \(entry.revision).")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                TextField("Contribution", text: $editText, axis: .vertical)
                    .font(Style.Typography.body())
                    .lineLimit(4...12)
                    .padding(14)
                    .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 16))
                Spacer()
            }
            .padding(16)
            .background(Style.Color.background.ignoresSafeArea())
            .navigationTitle("Edit contribution")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { editingEntry = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await store.edit(entryID: entry.id, content: editText, expectedRevision: entry.revision)
                            editingEntry = nil
                        }
                    }
                    .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func entryOrder(_ lhs: Entry, _ rhs: Entry) -> Bool {
        (lhs.created_at, lhs.id.uuidString) < (rhs.created_at, rhs.id.uuidString)
    }
}

private struct DemoPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Style.Typography.face(14, .semibold))
            .foregroundStyle(Style.Color.composerSendForeground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Style.Color.composerSend.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}

private struct DemoSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Style.Typography.face(14, .semibold))
            .foregroundStyle(Style.Color.primaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Style.Color.separator.opacity(configuration.isPressed ? 0.65 : 1), in: Capsule())
    }
}

private extension View {
    func demoCard(highlighted: Bool = false) -> some View {
        self
            .padding(16)
            .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(highlighted ? Style.Color.linkAccent : Style.Color.separator, lineWidth: highlighted ? 2 : 1)
            }
    }
}

private func displayName(for userID: UUID) -> String {
    switch userID {
    case MultiplayerDemoIdentity.userA: "Avery"
    case MultiplayerDemoIdentity.userB: "Blake"
    case MultiplayerDemoIdentity.userC: "Casey"
    default: "Someone"
    }
}

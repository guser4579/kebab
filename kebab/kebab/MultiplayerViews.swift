import PhotosUI
import SwiftUI
import Supabase
import UniformTypeIdentifiers

nonisolated enum InvitationAttachmentBlock: Equatable {
    case legacy, unavailable

    init?(serverCode: String?) {
        switch serverCode {
        case "K1181": self = .legacy
        case "K1182": self = .unavailable
        default: return nil
        }
    }

    var message: String {
        switch self {
        case .legacy: "This entry contains an older attachment. Edit the entry and reattach the original file or photo to share it."
        case .unavailable: "An attachment is unavailable. Edit the entry and reattach the original file or photo to share it."
        }
    }
}

struct MultiplayerShareView: View {
    let entry: Entry
    let feedViewModel: FeedViewModel
    @ObservedObject var profile: ProfileStore
    let isCurrent: () -> Bool
    let onDismiss: () -> Void
    let onSendToAI: (EntryMarkdownExport) -> Void

    @State private var flow = InvitationContinuation()
    @State private var name = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var loadingPhoto = false
    @State private var busy = false
    @State private var failure: String?
    @State private var attachmentBlock: InvitationAttachmentBlock?
    @State private var task: Task<Void, Never>?
    @FocusState private var field: Field?
    @AccessibilityFocusState private var errorFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var notices: TransientNoticeCenter
    private enum Field { case name, email }

    private var owner: UUID { entry.user_id }
    private var key: String { "\(owner).\(entry.id).reusable-invitation" }
    private var active: Bool {
        !Task.isCancelled && isCurrent() && scenePhase == .active &&
        feedViewModel.currentUserId == owner && feedViewModel.multiplayer?.supabase.auth.currentSession?.user.id == owner
    }
    private var title: String? {
        if attachmentBlock != nil { return "Entry can’t be shared" }
        return switch flow.step {
        case .menu: nil
        case .email: "Share by email"
        case .confirmCopy: "Copy Link"
        case .identity: "Help them recognize you"
        }
    }

    var body: some View {
        EntryPartialSheet(title: title, contentHandlesScrolling: true, onDismiss: onDismiss) {
            IntrinsicSheetScroll {
                VStack(spacing: 0) {
                    if let attachmentBlock {
                        explanation(attachmentBlock.message)
                            .accessibilityIdentifier("share-attachment-block")
                            .accessibilityFocused($errorFocused)
                            .padding(.bottom, Style.Spacing.x3)
                        EntryPartialSheetPrimary(title: "Done", action: onDismiss)
                    } else {
                        if let failure {
                            explanation(failure)
                                .accessibilityFocused($errorFocused)
                                .padding(.bottom, 12)
                        }
                        switch flow.step {
                        case .menu: menu
                        case .identity:
                            if let original = flow.offeredProfile { identity(original) }
                        case .email: emailForm
                        case .confirmCopy:
                            EntryPartialSheetPrimary(title: busy ? "Copying…" : "Copy Link") {
                                perform { await finish(email: nil) }
                            }
                            back
                        }
                    }
                }
                .disabled(busy)
                .padding(.top, 12)
                .padding(.bottom, EntryPartialSheetMetrics.bottomInset)
            }
            .id(flow.step)
        }
        .onDisappear { task?.cancel() }
        .onChange(of: failure) { _, error in errorFocused = error != nil }
        .onChange(of: attachmentBlock) { _, block in errorFocused = block != nil }
        .task(id: pickerItem) {
            guard let item = pickerItem else { return }
            loadingPhoto = true
            failure = nil
            let bytes = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, pickerItem == item else { return }
            loadingPhoto = false
            pickerItem = nil
            guard isCurrent(), feedViewModel.currentUserId == owner,
                  feedViewModel.multiplayer?.supabase.auth.currentSession?.user.id == owner,
                  case .identity = flow.step else { return }
            if let bytes, let image = ImageDecode.downsampled(bytes, maxPixel: 1200) {
                photo = image
            } else {
                failure = "Couldn’t read the photo. Choose another or continue without it."
            }
        }
    }

    private func explanation(_ text: String) -> some View {
        Text(text)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    @ViewBuilder private var menu: some View {
        EntryPartialSheetRow(title: "Share by email", action: { choose(.email) }) {
            Icon("email")
        } trailing: { EmptyView() }
        EntryPartialSheetRow(title: "Copy Link", action: { choose(.link) }) {
            Icon("link-02")
        } trailing: { EmptyView() }
        if !entry.isContentHidden {
            EntryPartialSheetRow(title: "Send to AI", action: {
                perform { await prepareMarkdown() }
            }) { Icon("ai-brain-03") } trailing: { EmptyView() }
            .accessibilityIdentifier("share-send-to-ai")
        }
    }

    private var back: some View {
        EntryPartialSheetBack {
            failure = nil
            field = nil
            flow.back()
        }.padding(.top, 4)
    }

    private func input(_ label: String, text: Binding<String>, target: Field) -> some View {
        TextField(label, text: text, prompt: Text(label).foregroundStyle(Style.Color.secondary))
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.primaryText)
            .keyboardType(target == .email ? .emailAddress : .default)
            .textInputAutocapitalization(target == .email ? .never : .words)
            .autocorrectionDisabled()
            .textContentType(target == .email ? .emailAddress : nil)
            .focused($field, equals: target)
            .submitLabel(.done)
            .onSubmit { field = nil }
            .padding(.vertical, 12).padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(Style.Color.composerBackground, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    @ViewBuilder private var emailForm: some View {
        input("Recipient’s email", text: $flow.email, target: .email)
        let address = flow.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        EntryPartialSheetPrimary(title: busy ? "Sharing…" : "Share", disabled: busy || address.isEmpty) {
            perform { await finish(email: address) }
        }
        .padding(.top, Style.Spacing.x4)
        back
    }

    @ViewBuilder private func identity(_ original: InvitationProfile) -> some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let photoTitle = original.avatar == nil ? "Add photo" : "Change photo"
        HStack(spacing: 14) {
            Group {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else if let reference = original.avatar {
                    JournalThumbnail(reference: reference)
                } else {
                    Circle().fill(Style.Color.composerBackground)
                        .overlay {
                            if trimmed.isEmpty {
                                Image(systemName: "person").foregroundStyle(Style.Color.secondary)
                            } else {
                                Text(trimmed.prefix(1).uppercased()).font(Style.Typography.body())
                            }
                        }
                }
            }
            .frame(width: 44, height: 44).clipShape(Circle()).accessibilityHidden(true)
            if photo != nil {
                Button {
                    photo = nil
                    failure = nil
                } label: {
                    Text("Remove selected photo").frame(minHeight: 44)
                }
            } else {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text(loadingPhoto ? "Loading photo…" : photoTitle)
                        .frame(minHeight: 44)
                }
                .disabled(loadingPhoto)
            }
            Spacer(minLength: 0)
        }
        .font(Style.Typography.authButton())
        .buttonStyle(.plain)
        .tint(Style.Color.primaryText)
        .foregroundStyle(Style.Color.primaryText)
        .padding(.horizontal, Style.Layout.entryContentPadding)
        .padding(.vertical, 12)
        input("Name or nickname", text: $name, target: .name)
            .onChange(of: name) { _, value in
                if value.count > 50 { name = String(value.prefix(50)) }
            }
        EntryPartialSheetPrimary(title: busy ? "Saving…" : "Save and continue",
                                 disabled: busy || loadingPhoto || !original.canSave(name, addingPhoto: photo != nil)) {
            perform {
                guard await authorize() else { return }
                let saved = await profile.applyEdits(
                    displayName: original.nameToSave(name) ?? "",
                    avatarEdit: photo.map(ProfileStore.AvatarEdit.replace) ?? .keep,
                    isCurrent: { active }
                )
                guard active else { return }
                if saved { resume() }
                else { failure = "Couldn’t save your profile. Try again or continue without the change." }
            }
        }
        .padding(.top, 16)
        Button("Skip", action: resume)
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.primaryText)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.top, 4)
    }

    private func perform(_ work: @escaping @MainActor () async -> Void) {
        guard active, !busy else { return }
        failure = nil
        busy = true
        task = Task { @MainActor in
            defer { busy = false }
            if active { await work() }
        }
    }

    private func authorize() async -> Bool {
        guard active else { return false }
        do {
            let root = try await feedViewModel.authorizedEntry(id: entry.id)
            guard active else { return false }
            guard let root, root.id == entry.id, root.user_id == owner, root.parent_id == nil,
                  !root.isTombstone, !root.isContentHidden else {
                failure = "This entry is no longer available to share."
                return false
            }
            return true
        } catch {
            if active { failure = "Couldn’t check this entry. Connect and try again." }
            return false
        }
    }

    private func choose(_ method: InvitationMethod) {
        perform {
            guard await authorize() else { return }
            let confirmed = await profile.refresh()
            guard active, flow.step == .menu else { return }
            let current = confirmed ? InvitationProfile(name: profile.displayName, avatar: profile.avatarReference) : nil
            let copyNow = flow.choose(method, profile: current)
            if let original = flow.offeredProfile {
                name = original.name ?? ""
            } else if copyNow {
                await finish(email: nil)
            }
        }
    }

    private func resume() {
        guard active, case .identity = flow.step else { return }
        failure = nil
        name = ""
        photo = nil
        pickerItem = nil
        loadingPhoto = false
        field = nil
        flow.resume()
    }

    private func prepareMarkdown() async {
        do {
            let export = try await feedViewModel.markdownExport(entryID: entry.id)
            guard active else { return }
            if let export { onSendToAI(export) }
            else { failure = "This entry isn’t available to export." }
        } catch {
            if active { failure = "Couldn’t prepare Markdown. Connect and try again." }
        }
    }

    private func finish(email: String?) async {
        guard await authorize() else { return }
        await send(email: email)
    }

    private func send(email address: String?) async {
        guard active, let repository = feedViewModel.multiplayer else { return }
        var draft = InvitationVault.read(ReusableInvitationDraft.self, key: key) ?? ReusableInvitationDraft()
        if !draft.isCurrent { draft = ReusableInvitationDraft() }
        guard InvitationVault.write(draft, key: key) else {
            notices.show("Couldn’t save this invitation. Try again.", tone: .error)
            return
        }
        do {
            if draft.expiresAt == nil {
                draft.expiresAt = try await repository.createInvitation(entryID: entry.id, operation: draft.operation)
                guard active else { return }
                guard InvitationVault.write(draft, key: key) else {
                    failure = "Couldn’t keep the link. Try again."
                    return
                }
            }
            guard active else { return }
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
                guard active else { return }
                InvitationVault.clear(deliveryKey)
                flow = InvitationContinuation()
                notices.show("Invitation sent", tone: .success)
            } else {
                guard draft.isCurrent else {
                    failure = "This link expired. Choose Copy Link to make a new one."
                    return
                }
                let url = draft.operation.link.url
                UIPasteboard.general.setItems([[UTType.url.identifier: url]], options: [.localOnly: true])
                flow.back()
                notices.show("Link copied", tone: .success)
            }
            await feedViewModel.refreshSharedEntry(entry.id)
        } catch {
            guard active else { return }
            let code = (error as? PostgrestError)?.code
            if let block = InvitationAttachmentBlock(serverCode: code) {
                attachmentBlock = block
                return
            }
            let message: String
            switch code {
            case "54000": message = "Sharing limit reached. Try again later."
            case "42501": message = "Only the owner can share this entry."
            default:
                if case FunctionsError.httpError(400, _) = error, address != nil {
                    message = "Check the email address and try again."
                } else {
                    message = address == nil ? "Couldn’t create a link. Try again." : "Couldn’t send the invitation. Try again."
                }
            }
            failure = message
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
    var openedAt: ContinuousClock.Instant?
    let open: (UUID, Date?) async -> Bool
    var viewerDisplayName: String?
    var onRead: () async -> Void = {}
    var openInvitation: (PendingInvitation) -> Void = { _ in }
    @State private var savedInvitation: PendingInvitation?
    @Environment(\.dismiss) private var dismiss
    @State private var isOpeningEntry = false
    @State private var requestDecisions: [UUID: (approve: Bool, mutationID: UUID)] = [:]
    @State private var resolvingRequest: UUID?
    @State private var requestError: String?
    @State private var refreshedRevision: Int?
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var restoredViewport = false
    @State private var reportedFirstRows = false
    @State private var decision: MultiplayerActivity?
    @State private var showsDecision = false
    @Environment(\.scenePhase) private var scenePhase

    private var accessRequests: [MultiplayerAccessRequest] { activity.accessRequests }
    private var linkRequests: [SharedEntryLinkRequest] { activity.linkRequests }

    private var groups: [ActivityGroup] {
        ActivityGroup.groups(activity.rows, scope: .inbox, at: .now,
                             pendingRequests: Set(accessRequests.map(\.id)))
    }

    var body: some View {
        let groups = self.groups
        let hasInboxContent = !groups.isEmpty || activity.canLoadEarlier ||
            !accessRequests.isEmpty || !linkRequests.isEmpty || savedInvitation != nil
        VStack(spacing: 0) {
            DetailHeaderBar(title: "Activity Center", onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    inboxStatus(hasInboxContent: hasInboxContent)
                    requests
                    LazyVStack(alignment: .leading, spacing: 0) {
                        activityGroups(groups)
                    }
                    .scrollTargetLayout()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityIdentifier("activity-inbox-scroll")
            .scrollPosition($scrollPosition)
            .scrollBounceBehavior(.always)
            .onChange(of: hasInboxContent) { hadContent, hasContent in
                // A first page has no previous row position to preserve.
                if !hadContent && hasContent { scrollPosition.scrollTo(edge: .top) }
            }
            .onChange(of: hasInboxContent, initial: true) { _, hasContent in
                if hasContent && !reportedFirstRows {
                    reportedFirstRows = true
                    LatencyDiagnostics.mark(.activityFirstContent, since: openedAt, count: activity.rows.count)
                }
            }
            .refreshable { await refresh(retrying: true) }
            .onChange(of: scrollPosition.viewID(type: ActivityGroup.ID.self)) { _, anchor in
                if let anchor { activity.viewportAnchor = anchor }
            }
            .onAppear {
                LatencyDiagnostics.mark(.activitySnapshotShown, since: openedAt, count: activity.rows.count)
                guard !restoredViewport else { return }
                restoredViewport = true
                if let anchor = activity.viewportAnchor, groups.contains(where: { $0.id == anchor }) {
                    scrollPosition.scrollTo(id: anchor, anchor: .top)
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Style.Color.background.ignoresSafeArea())
        .foregroundStyle(Style.Color.primaryText)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: scenePhase == .active ? refreshRevision : nil) {
            guard scenePhase == .active else { return }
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

    @ViewBuilder private func activityGroups(_ groups: [ActivityGroup]) -> some View {
        let currentGroups = groups
        let firstNew = currentGroups.first(where: \.unread)?.id
        let firstEarlier = currentGroups.first { !$0.unread }?.id
        ForEach(currentGroups) { group in
            VStack(alignment: .leading, spacing: 0) {
                if firstNew == group.id { heading("New") }
                if firstEarlier == group.id { heading("Earlier") }
                let row = group.latest
                let canExpand = group.rows.count > 1 && group.id.family != "reactions"
                let isExpanded = activity.expandedGroups.contains(group.id)
                Button {
                    if canExpand {
                        activity.toggleExpanded(group.id)
                    } else {
                        Task { await openActivity(row, group: group.rows) }
                    }
                } label: {
                    activityLabel(row, title: groupTitle(group), unread: group.unread,
                                  disclosure: canExpand ? isExpanded : nil,
                                  additionalActors: additionalActors(in: group))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("multiplayer-activity-row")
                .accessibilityValue(group.unread ? "Unread" : "Read")
                .accessibilityHint(canExpand
                    ? (isExpanded ? "Collapses the updates" : "Shows the individual updates")
                    : (row.entry_id != nil ? "Opens the entry or reply" : "Shows the update status"))
                if canExpand {
                    VerticalReveal(isExpanded: isExpanded) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(group.rows) { item in
                                Button {
                                    Task { await openActivity(item) }
                                } label: {
                                    activityLabel(item, title: action(for: item),
                                                  unread: item.read_at == nil, indented: true)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("activity-group-item")
                                .accessibilityValue(item.read_at == nil ? "Unread" : "Read")
                                .accessibilityHint("Opens this update")
                            }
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
        let isReminder = row.kind == "reminder_due"
        return HStack(alignment: .center, spacing: Style.Spacing.x2) {
            ActivityUnreadDot(isUnread: unread)
            ProfileRail(person: row.actor ?? .init(name: "Kebab"),
                        alignment: .center,
                        symbol: isReminder ? "clock-01" : nil,
                        underParentText: indented) {
                VStack(alignment: .leading, spacing: Style.Spacing.base) {
                    IdentityMetadata(person: row.actor ?? .init(
                        name: isReminder ? ReminderNotificationContent.title(displayName: viewerDisplayName) : "Someone"
                    ), metadata: Style.Timestamp.absolute(for: row.created_at))
                    if isReminder {
                        let payload = ReminderNotificationContent.Payload(
                            note: row.reminder_note, preview: previewLabel(for: row, rootContext: false)
                        )
                        Text(payload.primary)
                            .font(Style.Typography.body())
                            .lineLimit(4)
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
                    if !isReminder {
                        let needsExactPreview = disclosure == nil && ActivityReplyPreview.Target(row) != nil
                        let preview = previewLabel(for: row, rootContext: disclosure != nil && !indented)
                        if preview != nil || needsExactPreview {
                            Text(preview ?? " ")
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
                                .lineLimit(2, reservesSpace: needsExactPreview)
                                .accessibilityHidden(preview == nil)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Style.Spacing.x3)
        .padding(.leading, Style.Layout.entryContentPadding)
        .padding(.trailing, Style.Layout.entryContentPadding)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func previewLabel(for row: MultiplayerActivity, rootContext: Bool) -> String? {
        guard scenePhase == .active else { return nil }
        if rootContext { return row.root_label }
        guard ActivityReplyPreview.Target(row) != nil else { return row.root_label }
        return activity.presentation(for: row)?.preview ??
            (row.isReplyActivity ? ActivityReplyPreview.unavailable : nil)
    }

    private func action(for row: MultiplayerActivity) -> String {
        NotificationCopy.action(row, viewer: repository.supabase.auth.currentSession?.user.id,
                                ownership: activity.presentation(for: row)?.ownership)
    }

    private func groupTitle(_ group: ActivityGroup) -> String {
        if group.id.family == "reactions", group.rows.count > 1 {
            return NotificationCopy.action(for: group.rows, latest: group.latest,
                                           viewer: repository.supabase.auth.currentSession?.user.id, ownership: nil)
        }
        if group.rows.count == 1 { return action(for: group.latest) }
        if group.id.family == "replies" { return "\(group.rows.count) replies on a shared entry" }
        if group.id.family == "joins" { return "\(group.rows.count) people joined a shared entry" }
        return "\(group.rows.count) sharing updates"
    }

    private func additionalActors(in group: ActivityGroup) -> String? {
        var seen = Set([group.latest.actor?.name].compactMap { $0 })
        let names = group.rows.dropFirst().compactMap(\.actor?.name).filter { seen.insert($0).inserted }
        guard !names.isEmpty else { return nil }
        let visible = names.prefix(2).joined(separator: ", ")
        return names.count > 2 ? "Also from \(visible) and others" : "Also from \(visible)"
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
        // Exact-content activity is acknowledged by the destination's
        // viewport, regardless of where the navigation started.
        let unread = (group ?? [row]).filter { !$0.requiresTargetExposure && $0.read_at == nil }.map(\.id)
        if activity.enqueue(.read, ids: unread) {
            Task { await saveActivityChanges() }
        }
    }

    private func decisionDestination(_ row: MultiplayerActivity) -> some View {
        ActivityDecisionDetail(title: row.title(viewer: repository.supabase.auth.currentSession?.user.id), date: row.created_at)
    }

    /// Keep status reachable on an unfilled viewport. Refreshing a loaded
    /// inbox leaves its rows and their positions undisturbed.
    @ViewBuilder private func inboxStatus(hasInboxContent: Bool) -> some View {
        let error = requestError ?? activity.actionError
        let failed = !hasInboxContent && (activity.state == .failed || activity.decisionsFailed)
        let loading = !hasInboxContent && !activity.hasAppliedPage &&
            (activity.state == .initialLoading || activity.state == .refreshing)
        let empty = !hasInboxContent && (activity.state == .confirmedEmpty ||
            (activity.hasAppliedPage && (activity.state == .loaded || activity.state == .refreshing)))
        if error != nil || failed || loading || empty {
            VStack(alignment: .leading, spacing: Style.Spacing.base) {
                if let error { Text(error) }
                if failed {
                    Text("Couldn’t load activity. Pull down to try again.")
                        .accessibilityIdentifier("activity-load-failed")
                } else if loading {
                    VStack(alignment: .leading, spacing: Style.Spacing.x3) {
                        ForEach(0..<3) { _ in
                            ProfileRail(person: .init(name: "Activity")) {
                                VStack(alignment: .leading, spacing: Style.Spacing.base) {
                                    Text("Activity").font(Style.Typography.meta())
                                    Text("Loading activity").font(Style.Typography.body())
                                }
                            }
                        }
                    }
                    .redacted(reason: .placeholder)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading activity")
                } else if empty {
                    Text("No activity yet")
                        .font(Style.Typography.body())
                        .foregroundStyle(Style.Color.primaryText)
                }
            }
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Style.Layout.entryContentPadding)
        }
    }

    private func refresh(followingSignal: Bool = false, retrying: Bool = false) async {
        let viewer = repository.supabase.auth.currentSession?.user.id
        let local = InvitationVault.pending
        savedInvitation = viewer.flatMap { local?.belongs(to: $0) == true ? local : nil }
        async let page: Void = activity.refresh(followingSignal: followingSignal, retrying: retrying)
        await activity.refreshDecisions()
        await page
        await saveActivityChanges()
    }

    private func decide(_ request: SharedEntryLinkRequest, approve: Bool) async {
        guard resolvingRequest == nil else { return }
        resolvingRequest = request.id
        requestError = nil
        defer { resolvingRequest = nil }
        do {
            try await repository.decideLinkRequest(request.id, approve: approve)
            activity.resolveDecision(id: request.id)
        } catch {
            requestError = "Couldn’t resolve the request. Pull down to try again."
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
            activity.resolveDecision(id: request.id)
            requestDecisions.removeValue(forKey: request.id)
        } catch {
            requestError = "Couldn’t resolve the request. Pull down to try again."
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

struct ActivityUnreadDot: View {
    let isUnread: Bool

    var body: some View {
        Circle()
            .fill(isUnread ? Style.Color.activityAccent : .clear)
            .frame(width: 7, height: 7)
            .accessibilityHidden(true)
    }
}

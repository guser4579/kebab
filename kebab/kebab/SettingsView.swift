//
//  SettingsView.swift
//  kebab
//

import SwiftUI

struct SettingsView: View {

    let onClose: () -> Void
    /// Whether the panel is currently presented. The panel itself is
    /// always-mounted (parked offscreen when closed), so the ambient field
    /// uses this to stop ticking while nothing is visible.
    let isOpen: Bool
    /// Reports whether a detail page is currently pushed, so the host can
    /// suspend the panel's swipe-to-feed dismissal while inside a submenu:
    /// back navigation must resolve one level at a time (Submenu → Menu →
    /// Feed), never tear the whole panel down from a sub-screen.
    @Binding var isDetailPresented: Bool
    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject var profileStore: ProfileStore

    @AppStorage("kebab.appearance") private var appearance = "dark"

    /// The panel's pushed detail pages.
    private enum Detail {
        case account
        case appearance
        case manageAccount
        case feedback
    }

    /// In-panel push state: a detail slides in from the right over the menu
    /// root, same manual offset choreography as the panel itself (never
    /// NavigationStack — settings lives outside any nav).
    @State private var openDetail: Detail? = nil
    /// Live finger translation while dragging the open detail page back.
    @State private var detailDragOffset: CGFloat = 0

    @State private var legalPolicy: LegalPolicy?
    @State private var showPendingExit = false
    @State private var isDeleteConfirmPresented = false
    @State private var isDeleting = false
    @State private var deleteErrorMessage: String?

    private static let pushTransition: Animation = .spring(response: 0.36, dampingFraction: 1.0)

    private let rowPaddingVertical: CGFloat = 12
    private let rowPaddingHorizontal: CGFloat = 16
    private let containerCornerRadius: CGFloat = 16
    private let avatarSize: CGFloat = 64
    /// Internal top and bottom padding of the fixed feedback container.
    ///
    /// Sized from the geometry, not from taste. The container's bottom corners
    /// are concentric with the display — around a 55pt radius once the 8pt
    /// gutter is subtracted — and SwiftUI will not draw a corner larger than
    /// half the surface's shorter side, so the surface has to clear about
    /// 110pt of height before that curve can resolve at all. Below it the
    /// corner is capped at `height / 2` and the gutter visibly widens through
    /// the turn. With a 24pt content row this padding puts the container at
    /// 120pt, where the concentric bottom resolves in full with room to
    /// spare. Shrinking it back is what re-clamps the corner.
    private let feedbackCTAVerticalPadding: CGFloat = 48

    /// Measured height of that container, so the menu's scroll area can
    /// reserve room for it instead of hiding rows underneath it.
    @State private var feedbackCTAHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // One ambient field for the entire settings hierarchy —
                // mounted once behind the root and every pushed page, so
                // navigating reads as movement through a single living
                // environment and no push spawns a second renderer.
                MetaballBackground.ambient(paused: !isOpen)
                    .ignoresSafeArea()

                rootPage
                    .accessibilityElement(children: isOpen && openDetail == nil ? .contain : .ignore)
                    .accessibilityHidden(!isOpen || openDetail != nil)
                    // Pages are transparent planes over the shared field, so
                    // root and detail tile edge-to-edge during the slide
                    // (full-width travel, not parallax) — anything less and
                    // the two transparent pages would overlap mid-push.
                    .offset(x: openDetail != nil
                        ? -geometry.size.width + detailDragOffset
                        : 0)

                detailPage(.account, geometry: geometry) {
                    AccountPageView(
                        profileStore: profileStore,
                        authViewModel: authViewModel,
                        isOpen: openDetail == .account,
                        onBack: { closeDetail() }
                    )
                }

                detailPage(.appearance, geometry: geometry) {
                    appearancePage
                }

                detailPage(.manageAccount, geometry: geometry) {
                    manageAccountPage
                }

                detailPage(.feedback, geometry: geometry) {
                    FeedbackPageView(
                        profileStore: profileStore,
                        authViewModel: authViewModel,
                        isOpen: openDetail == .feedback,
                        onBack: { closeDetail() }
                    )
                }
            }
            // Detail pages wait one panel-width to the right; without
            // clipping they would poke out past the closed panel and sit over
            // the feed (closed −width + parked +width = on screen).
            .clipped()
        }
        .background(Style.Color.background)
        .ignoresSafeArea(edges: .all)
        .onChange(of: openDetail) { _, detail in
            isDetailPresented = detail != nil
        }
        .accessibilityHidden(!isOpen || legalPolicy != nil)
        .sheet(item: $legalPolicy) { LegalPolicyView(policy: $0) }
        .alert("Sign out and discard local work?", isPresented: $showPendingExit) {
            Button("Stay signed in", role: .cancel) {}
            Button("Discard and sign out", role: .destructive) {
                Task { await authViewModel.signOut() }
            }
        } message: {
            Text("Signing out removes drafts and changes that haven’t synced from this device. Stay signed in to finish or retry them.")
        }
        .alert("Delete your account?", isPresented: $isDeleteConfirmPresented) {
            Button("Delete account", role: .destructive) {
                Task { await handleDeleteAccount() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This permanently removes your profile, collections, entries and comments. Other people’s replies can remain in shared conversations. You can’t undo this.")
        }
        .alert(
            "Couldn\u{2019}t delete account",
            isPresented: Binding(
                get: { deleteErrorMessage != nil },
                set: { if !$0 { deleteErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                deleteErrorMessage = nil
            }
        } message: {
            if let deleteErrorMessage {
                Text(deleteErrorMessage)
            }
        }
    }

    private func handleDeleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await authViewModel.deleteAccount()
            // Success tears down the session; RootView presents the welcome
            // screen. Nothing left to do here.
        } catch {
            deleteErrorMessage = "Your account wasn\u{2019}t deleted. Check your connection and try again."
        }
    }

    private func closeDetail() {
        withAnimation(Self.pushTransition) {
            openDetail = nil
            detailDragOffset = 0
        }
    }

    /// Shared push container: parks the page one width right when closed,
    /// tracks the drag-back finger when open. Parked pages must not hit-test
    /// (clipping hides their pixels but NOT their hit area, so an invisible
    /// page would silently eat every touch meant for the feed).
    private func detailPage<Content: View>(
        _ detail: Detail,
        geometry: GeometryProxy,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isOpen = openDetail == detail
        return content()
            // The pages are transparent planes, and a plain stack only
            // hit-tests where it has drawn something — which silently killed
            // the back-drag over a page's empty regions. The whole visible
            // plane is the page; the whole plane takes the gesture.
            .contentShape(Rectangle())
            .offset(x: (isOpen ? detailDragOffset : 0) + (isOpen ? 0 : geometry.size.width))
            .allowsHitTesting(isOpen)
            .accessibilityElement(children: isOpen ? .contain : .ignore)
            .accessibilityHidden(!isOpen)
            .simultaneousGesture(
                DragGesture(minimumDistance: 15)
                    .onChanged { value in
                        guard openDetail == detail else { return }
                        // Only a horizontally-dominant drag is back
                        // navigation — the detail pages scroll now, and a
                        // vertical scroll with sideways drift must not tug
                        // the page.
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        // Only rightward movement pulls the page back.
                        detailDragOffset = max(0, value.translation.width)
                    }
                    .onEnded { value in
                        guard openDetail == detail else { return }
                        let projected = value.predictedEndTranslation.width
                        let isHorizontal = abs(value.translation.width) > abs(value.translation.height)
                        if isHorizontal, value.translation.width > 80 || projected > 200 {
                            closeDetail()
                        } else {
                            withAnimation(Self.pushTransition) {
                                detailDragOffset = 0
                            }
                        }
                    }
            )
    }

    // MARK: - Root page (menu)

    private var rootPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: Style.Layout.pageHeaderTopOffset)

            headerRow(title: "Menu", showsBack: false)

            Color.clear
                .frame(height: 12)

            // The hairline stays in the layout at its exact 1pt height but
            // renders clear, so the ambient field flows uninterrupted under
            // the header without the profile card moving a pixel.
            divider
                .opacity(0)

            // The navigation scrolls; the feedback container does not. The
            // scroll area reserves exactly what the container occupies —
            // its measured height plus the gutter it floats on and the gap
            // above it — so the last menu row can always be scrolled clear
            // of it however short the screen is.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    profileCard

                    Color.clear
                        .frame(height: 16)

                    menuGroup
                }
                .padding(.horizontal, 16)
                // One 16pt rhythm around the cards: top inset, side gutters,
                // and the gap between containers all match.
                .padding(.top, 16)
                .padding(.bottom, feedbackCTAHeight + BottomEdgeSurface.gutter + 24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // The feedback invitation holds the bottom edge, apart from the
        // everyday navigation above and fixed against it: it is one of
        // Kebab's bottom-of-screen surfaces, sharing the partial sheets'
        // gutter and their concentric relationship to the phone's own
        // bottom corners.
        .overlay(alignment: .bottom) {
            feedbackCTA
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newValue in
                    feedbackCTAHeight = newValue
                }
                .padding(.horizontal, BottomEdgeSurface.gutter)
                .padding(.bottom, BottomEdgeSurface.gutter)
        }
    }

    // MARK: - Appearance page (pushed)

    private var appearancePage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: Style.Layout.pageHeaderTopOffset)

            headerRow(title: "Appearance", showsBack: true)

            Color.clear
                .frame(height: 12)

            // Invisible at its exact 1pt footprint (menu-root rule): the
            // shared field flows uninterrupted under the header.
            divider
                .opacity(0)

            appearancePicker
                .padding(.horizontal, 16)
                .padding(.top, 24)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - Header

    private func headerRow(title: String, showsBack: Bool) -> some View {
        HStack(spacing: Style.Spacing.x2) {
            if showsBack {
                BackChevronButton(footprint: .compact, action: closeDetail)
            }

            Text(title)
                .font(Style.Typography.face(18, .medium))
                .foregroundColor(Style.Color.primaryText)

            Spacer(minLength: 0)

            // Close belongs to the Menu root only: a sub-screen offers one
            // exit — back — so the panel can't be torn down mid-flow.
            if !showsBack {
                Button {
                    onClose()
                } label: {
                    Icon("close")
                        .foregroundColor(Style.Color.primaryText)
                }
                .accessibilityLabel("Close settings")
            }
        }
        .padding(.horizontal, 16)
    }

    private var divider: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Profile card (identity display)

    /// Identity display, not a button — the card itself no longer navigates.
    /// The single interactive element is the Edit profile action at its foot.
    private var profileCard: some View {
        VStack(spacing: Style.Spacing.x3) {
            cardAvatar

            VStack(spacing: Style.Spacing.base) {
                if let name = profileStore.displayName, !name.isEmpty {
                    Text(name)
                        .font(Style.Typography.face(16, .medium))
                        .foregroundColor(Style.Color.primaryText)
                        .lineLimit(1)
                }

                Text(authViewModel.currentUserEmail ?? "")
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Color.clear
                .frame(height: Style.Spacing.base)

            // The secondary-CTA treatment (quiet fill, full capsule),
            // inverted for the card surface: the app background reads as the
            // recessed button color on the raised card in both schemes.
            Button {
                withAnimation(Self.pushTransition) {
                    openDetail = .account
                }
            } label: {
                Text("Edit profile")
                    .font(Style.Typography.authButton())
                    .foregroundColor(Style.Color.primaryText)
                    .frame(height: Style.Layout.composerSingleLineHeight)
                    .frame(maxWidth: .infinity)
                    .background(Style.Color.background, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, rowPaddingHorizontal)
        .frame(maxWidth: .infinity)
        .background(Style.Color.composerBackground)
        .clipShape(RoundedRectangle(cornerRadius: containerCornerRadius))
    }

    @ViewBuilder
    private var cardAvatar: some View {
        if let reference = profileStore.avatarReference {
            JournalThumbnail(reference: reference)
                .frame(width: avatarSize, height: avatarSize)
                .clipShape(Circle())
        } else {
            Circle()
                .fill(Style.Color.composerSend)
                .frame(width: avatarSize, height: avatarSize)
                .overlay(
                    Text(avatarInitial)
                        .font(Style.Typography.face(26, .semibold))
                        .foregroundColor(Style.Color.composerSendForeground)
                )
        }
    }

    private var avatarInitial: String {
        let source = profileStore.displayName ?? authViewModel.currentUserEmail
        guard let first = source?.trimmingCharacters(in: .whitespaces).first else { return "" }
        return String(first).uppercased()
    }

    // MARK: - Menu group

    /// One container, one row per destination. New destinations are new
    /// rows here (or a new labeled group once a section grows enough to
    /// earn a label), never new inline controls — detail lives one level
    /// deeper.
    private var menuGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            navigationRow(
                label: "Appearance",
                icon: "contrast",
                value: appearanceDisplayName
            ) {
                withAnimation(Self.pushTransition) {
                    openDetail = .appearance
                }
            }

            rowDivider

            navigationRow(
                label: "Manage account",
                icon: "user-square",
                value: nil
            ) {
                withAnimation(Self.pushTransition) {
                    openDetail = .manageAccount
                }
            }

            rowDivider
            navigationRow(label: LegalPolicy.privacy.title, icon: "file-01", value: nil) {
                legalPolicy = .privacy
            }

            rowDivider
            navigationRow(label: LegalPolicy.terms.title, icon: "file-01", value: nil) {
                legalPolicy = .terms
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Style.Color.composerBackground)
        .clipShape(RoundedRectangle(cornerRadius: containerCornerRadius))
    }

    private func navigationRow(
        label: String,
        icon: String,
        value: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Style.Spacing.x3) {
                Icon(icon)
                    .foregroundColor(Style.Color.secondary)

                Text(label)
                    .font(Style.Typography.body())
                    .foregroundColor(Style.Color.primaryText)

                Spacer(minLength: 0)

                if let value {
                    Text(value)
                        .font(Style.Typography.meta())
                        .foregroundColor(Style.Color.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Style.Color.secondary)
            }
            .padding(.vertical, rowPaddingVertical)
            .padding(.horizontal, rowPaddingHorizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Manage account page (pushed)

    /// Account/session lifecycle only — profile editing lives behind Edit
    /// profile, never here.
    private var manageAccountPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: Style.Layout.pageHeaderTopOffset)

            headerRow(title: "Manage account", showsBack: true)

            Color.clear
                .frame(height: 12)

            // Invisible at its exact 1pt footprint (menu-root rule).
            divider
                .opacity(0)

            accountGroup
                .padding(.horizontal, 16)
                .padding(.top, 24)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Sign out and delete share one grouped container — the account's exit
    /// paths together, the destructive one last in red.
    private var accountGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                guard let owner = authViewModel.currentUserId else { return }
                if FirstExperience(owner: owner).hasEditableWork() ||
                    !authViewModel.draftPhotos.slots.isEmpty || OutboxStore().hasPendingWork(owner: owner) {
                    showPendingExit = true
                } else {
                    Task { await authViewModel.signOut() }
                }
            } label: {
                HStack {
                    Text("Sign out")
                        .font(Style.Typography.body())
                        .foregroundColor(Style.Color.primaryText)
                    Spacer(minLength: 0)
                    Icon("logout-05")
                        .foregroundColor(Style.Color.secondary)
                }
                .padding(.vertical, rowPaddingVertical)
                .padding(.horizontal, rowPaddingHorizontal)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isDeleting)

            rowDivider

            Button {
                isDeleteConfirmPresented = true
            } label: {
                HStack {
                    Text("Delete account")
                        .font(Style.Typography.body())
                        .foregroundColor(Style.Color.destructive)
                    Spacer(minLength: 0)
                    if isDeleting {
                        ProgressView()
                            .tint(Style.Color.secondary)
                    } else {
                        Icon("trash-2")
                            .foregroundColor(Style.Color.destructive)
                    }
                }
                .padding(.vertical, rowPaddingVertical)
                .padding(.horizontal, rowPaddingHorizontal)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isDeleting)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Style.Color.composerBackground)
        .clipShape(RoundedRectangle(cornerRadius: containerCornerRadius))
    }

    // MARK: - Feedback CTA

    /// One clean, solid floating surface: the same material the menu groups
    /// above it are made of, no border, no hairline, nothing behind it.
    /// Icon and label share one tint, so they read as one thing.
    ///
    /// It shares the partial sheets' gutter and their concentric-bottom rule
    /// through `BottomEdgeSurface`, but not their shape: its top corners are a
    /// container's, not a sheet's. Modest fixed corners on top, deep
    /// device-concentric ones underneath — that asymmetry is what makes this
    /// read as mounted to the bottom of the screen rather than as another
    /// sheet that opened there.
    ///
    /// The surface is deliberately tall. Its height is what lets the bottom
    /// corners complete their curve; see `feedbackCTAVerticalPadding`. The row
    /// itself is unchanged and simply centers in the space.
    private var feedbackCTA: some View {
        Button {
            withAnimation(Self.pushTransition) {
                openDetail = .feedback
            }
        } label: {
            HStack(spacing: Style.Spacing.x2) {
                Icon("question")
                    .foregroundColor(Style.Color.primaryText)

                Text("send feedback")
                    .font(Style.Typography.face(16, .medium))
                    .foregroundColor(Style.Color.primaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, feedbackCTAVerticalPadding)
            .padding(.horizontal, rowPaddingHorizontal)
            .contentShape(Rectangle())
            .bottomEdgeSurface(
                shape: BottomEdgeSurface.fixedContainerShape,
                fill: Style.Color.composerBackground
            )
        }
        .buttonStyle(.plain)
    }

    private var appearanceDisplayName: String {
        switch appearance {
        case "system": return "System"
        case "light": return "Light"
        default: return "Dark"
        }
    }

    // MARK: - Appearance picker (detail content)

    // Stacked option rows with a trailing tick on the active one — the
    // app's selection language (flat rows choose, tick marks the choice).
    private var appearancePicker: some View {
        VStack(alignment: .leading, spacing: 0) {
            appearanceRow("System", value: "system", icon: "contrast")
            rowDivider
            appearanceRow("Light", value: "light", icon: "sun-01")
            rowDivider
            appearanceRow("Dark", value: "dark", icon: "moon-02")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Style.Color.composerBackground)
        .clipShape(RoundedRectangle(cornerRadius: containerCornerRadius))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, rowPaddingHorizontal)
    }

    private func appearanceRow(_ label: String, value: String, icon: String) -> some View {
        Button {
            guard appearance != value else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                appearance = value
            }
        } label: {
            HStack(spacing: Style.Spacing.x3) {
                Icon(icon)
                    .foregroundColor(Style.Color.secondary)

                Text(label)
                    .font(Style.Typography.body())
                    .foregroundColor(Style.Color.primaryText)

                Spacer(minLength: 0)

                if appearance == value {
                    Icon("tick-02")
                        .foregroundColor(Style.Color.composerSend)
                }
            }
            .padding(.vertical, rowPaddingVertical)
            .padding(.horizontal, rowPaddingHorizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

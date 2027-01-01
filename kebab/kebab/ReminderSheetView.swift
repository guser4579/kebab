//
//  ReminderSheetView.swift
//  kebab
//

import SwiftUI

/// The reminder flow: one decision per sheet.
///
/// Choose when, confirm the timing, then optionally add a note.
/// The first step also offers the saved reminder when editing.
///
/// Chrome matches the entry action sheet exactly — grabber, centered title,
/// action rows, drag-to-dismiss — and every step terminates the same way:
/// last interactive element, then the sheet's bottom inset. The sheet hugs
/// its content; there is no fixed height anywhere.
struct ReminderSheetView: View {

    let entry: Entry
    /// The saved reminder can be edited in place or replaced with a preset.
    let existing: EntryReminder?
    let authorization: ReminderAuthorization
    /// Persist. Returns the outcome so a permission refusal can be shown
    /// in place instead of pretending the reminder is active.
    let onSet: (ReminderMode, Date, String?) async -> ReminderSaveOutcome
    let onRemove: () -> Void
    let onDismiss: () -> Void

    private enum Expanded {
        case date
        case time
    }

    @State private var step: ReminderFlowStep
    @State private var mode: ReminderMode
    @State private var fireAt: Date
    /// A Random reminder's instant, carried untouched through the flow.
    /// Regenerated only when the user explicitly picks Random again.
    @State private var randomFireAt: Date?
    @State private var note: String
    @State private var expanded: Expanded?
    @State private var isSaving = false
    /// Set after a save attempt the OS refused, so the sheet can tell the
    /// truth without lying about an active reminder.
    @Environment(\.scenePhase) private var scenePhase
    @State private var refreshedPermission: ReminderAuthorization?
    @State private var permissionRefused = false
    @State private var pastTimeWarning = false
    @FocusState private var isNoteFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Same terminal inset the entry action sheet uses below its last
    /// control — the app's one bottom-sheet ending.
    private let sheetBottomInset = EntryPartialSheetMetrics.bottomInset
    // Text-input metrics, matching the Account screen's name field.
    private static let fieldPaddingVertical: CGFloat = 12
    private static let fieldPaddingHorizontal: CGFloat = 16
    private static let fieldCornerRadius: CGFloat = 16

    init(
        entry: Entry,
        existing: EntryReminder?,
        start: ReminderSheetStart = .choices,
        authorization: ReminderAuthorization,
        onSet: @escaping (ReminderMode, Date, String?) async -> ReminderSaveOutcome,
        onRemove: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.entry = entry
        self.existing = existing
        self.authorization = authorization
        self.onSet = onSet
        self.onRemove = onRemove
        self.onDismiss = onDismiss
        _step = State(initialValue: start.initialStep(existingMode: existing?.mode))
        _mode = State(initialValue: existing?.mode ?? .scheduled)
        _fireAt = State(initialValue: existing?.fireAt ?? ReminderSchedule.tomorrowMorning(from: Date()))
        _randomFireAt = State(initialValue: existing?.mode == .random ? existing?.fireAt : nil)
        _note = State(initialValue: existing?.trimmedNote ?? "")
        _expanded = State(initialValue: nil)
    }

    private var isEditingExisting: Bool { existing != nil }

    private var remindersUnavailable: Bool {
        permissionRefused || (refreshedPermission ?? authorization) == .denied
    }

    var body: some View {
        EntryPartialSheet(title: isEditingExisting ? "Reminder" : "Remind me", onDismiss: onDismiss) {
            switch step {
            case .choosing:
                choosingStep
            case .timing:
                timingStep
            case .randomConfirmation:
                randomStep
            case .note:
                noteStep
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let status = await UserNotificationScheduler().authorizationStatus()
            guard !Task.isCancelled else { return }
            refreshedPermission = status
            if status.canDeliver { permissionRefused = false }
            if step == .note, let target = mode == .random ? randomFireAt : fireAt,
               ReminderSchedule.isInPast(target) { returnToTiming() }
        }
    }

    // MARK: - Step 1 · Choose when

    private var choosingStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            if pastTimeWarning {
                Text("That time has passed. Choose a new time to set the reminder.")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.bottom, 8)
            }
            // Known-denied permission is worth saying before the user walks
            // the flow, not only at the end of it.
            if remindersUnavailable {
                permissionBlock
                    .padding(.bottom, Style.Spacing.x2)
            }

            // One `now` for the whole list, so every row's label and the
            // decision about which rows exist agree with each other.
            let now = Date()

            if let existing {
                EntryPartialSheetRow(title: "Edit current reminder", stackTrailingAtAccessibilitySize: true, action: {
                    advance(to: .confirmation(for: existing.mode))
                }) {
                    Icon(existing.mode == .random ? "shuffle" : "calendar-04")
                } trailing: {
                    Text(ReminderDisplay.affordanceLabel(for: existing, canDeliver: true, now: now))
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                }
            }

            ForEach(ReminderPreset.available(at: now)) { preset in
                choiceRow(preset, now: now)
            }

            if isEditingExisting { removeReminder }
        }
        .padding(.top, 12)
        .padding(.bottom, sheetBottomInset)
    }

    private func choiceRow(_ preset: ReminderPreset, now: Date) -> some View {
        EntryPartialSheetRow(title: preset.label, stackTrailingAtAccessibilitySize: true, action: { select(preset) }) {
            presetIcon(for: preset)
        } trailing: {
            if preset != .random && preset != .pickADate,
               let prefill = ReminderSchedule.prefill(for: preset, from: now) {
                Text(ReminderDisplay.dayAndTime(for: prefill, now: now))
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
            }
        }
    }

    @ViewBuilder
    private func presetIcon(for preset: ReminderPreset) -> some View {
        switch preset {
        case .laterToday:
            Image(systemName: "clock")
                .font(.system(size: 16, weight: .regular))
        case .tomorrow:
            Icon("sun-01")
        case .inAWeek:
            Icon("calendar-04")
        case .pickADate:
            Icon("date-time")
        case .random:
            Icon("shuffle")
        }
    }

    private func select(_ preset: ReminderPreset) {
        pastTimeWarning = false
        switch preset {
        case .random:
            mode = .random
            // Explicitly picking Random is the ONE thing that generates a
            // new instant. Navigating the flow never does.
            randomFireAt = ReminderSchedule.randomFireDate(from: Date())
            expanded = nil
        case .pickADate:
            mode = .scheduled
            fireAt = ReminderSchedule.pickADateDefault(from: Date())
            expanded = .date
        case .laterToday, .tomorrow, .inAWeek:
            // A row that has no prefill is never rendered, so nil here can
            // only mean the clock crossed the cutoff between draw and tap:
            // leave the selector up rather than open the editor on a
            // meaningless time.
            guard let prefill = ReminderSchedule.prefill(for: preset, from: Date()) else { return }
            mode = .scheduled
            fireAt = prefill
            expanded = nil
        }
        advance(to: .confirmation(for: mode))
    }

    // MARK: - Step 2 · Confirm the timing

    private var timingStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            valueRow(
                title: "Date",
                value: ReminderDisplay.day(for: fireAt),
                isOpen: expanded == .date
            ) {
                toggle(.date)
            }

            if expanded == .date {
                DatePicker(
                    "",
                    selection: $fireAt,
                    in: Date()...,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(Style.Color.primaryText)
                .padding(.horizontal, Style.Spacing.x2)
            }


            valueRow(
                title: "Time",
                value: ReminderDisplay.time(for: fireAt),
                isOpen: expanded == .time
            ) {
                toggle(.time)
            }

            if expanded == .time {
                // Native wheel mechanics (locale, 12/24-hour, accessibility)
                // inside Kebab's surface — familiar behavior, our language.
                DatePicker(
                    "",
                    selection: $fireAt,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }

            if pastTimeWarning {
                Text("That time has already passed \u{2014} pick a later one.")
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.destructive)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .padding(.top, Style.Spacing.x2)
            }

            actions(
                primaryTitle: "Next",
                primaryAction: advanceFromTiming
            )
        }
        .padding(.top, Style.Spacing.x2)
    }

    private func advanceFromTiming() {
        guard !ReminderSchedule.isInPast(fireAt) else {
            withAnimation(.easeOut(duration: 0.2)) { pastTimeWarning = true }
            return
        }
        pastTimeWarning = false
        expanded = nil
        advance(to: .note)
    }

    private func toggle(_ target: Expanded) {
        isNoteFocused = false
        withAnimation(.easeOut(duration: 0.2)) {
            expanded = expanded == target ? nil : target
        }
    }

    private func valueRow(
        title: String,
        value: String,
        isOpen: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Style.Spacing.x3) {
                Text(title)
                    .font(Style.Typography.body())
                    .foregroundColor(Style.Color.primaryText)

                Spacer(minLength: 0)

                Text(value)
                    .font(Style.Typography.body())
                    .foregroundColor(isOpen ? Style.Color.primaryText : Style.Color.secondary)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Style.Color.secondary)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 2 (Random) · The promise

    /// Random says exactly one thing about its timing — the 30-day promise.
    /// The generated instant is never rendered, never counted down, never
    /// narrowed.
    private var randomStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Icon("shuffle", glyphSize: 18, gridSize: 18)
                        .foregroundColor(Style.Color.primaryText)
                    Text(ReminderDisplay.randomAffordanceLabel)
                        .font(Style.Typography.face(16, .medium))
                        .foregroundColor(Style.Color.primaryText)
                }

                Text(ReminderDisplay.randomPromise)
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.secondary)
                    .lineSpacing(Style.Typography.metaLineHeight - 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Style.Spacing.x4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Style.Color.composerBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Style.Color.separator, lineWidth: 1)
                    )
            )
            .padding(.horizontal, Style.Layout.entryContentPadding)

            actions(
                primaryTitle: "Next",
                primaryAction: { advance(to: .note) }
            )
        }
        .padding(.top, Style.Spacing.x4)
    }

    // MARK: - Step 3 · Optional context

    private var noteStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                // Kebab's standard text-input chrome, identical to the
                // Account screen's name field: composer surface, 16pt
                // corner, 12/16 insets, body type, no border. Multiline
                // stays — only the container's language is shared.
                TextField("Add a note for later", text: $note,
                          prompt: Text("Add a note for later").foregroundStyle(Style.Color.tertiary),
                          axis: .vertical)
                    .font(Style.Typography.body())
                    .foregroundColor(Style.Color.primaryText)
                    .tint(Style.Color.composerSend)
                    .lineLimit(1...4)
                    .focused($isNoteFocused)
                    .padding(.vertical, Self.fieldPaddingVertical)
                    .padding(.horizontal, Self.fieldPaddingHorizontal)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Style.Color.composerBackground)
                    .clipShape(RoundedRectangle(cornerRadius: Self.fieldCornerRadius))
                    .onChange(of: note) { _, newValue in
                        if newValue.count > EntryReminder.noteCharacterLimit {
                            note = String(newValue.prefix(EntryReminder.noteCharacterLimit))
                        }
                    }

                Text("Optional. Only you can see this reminder.")
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.secondary)
                    .padding(.leading, Style.Spacing.base)
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)

            if remindersUnavailable {
                permissionBlock
                    .padding(.top, Style.Spacing.x4)
            }

            actions(
                primaryTitle: "Set reminder",
                primaryAction: commit,
                primaryDisabled: isSaving || remindersUnavailable,
                // The optional-note line sits closer to its field than the
                // other steps' content does, so this step earns a wider
                // gap before the CTA.
                ctaTopSpacing: 24
            )
        }
        .padding(.top, Style.Spacing.x4)
    }

    // MARK: - Actions

    private func actions(
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        primaryDisabled: Bool = false,
        ctaTopSpacing: CGFloat = Style.Spacing.x4
    ) -> some View {
        VStack(spacing: 0) {
            EntryPartialSheetPrimary(title: primaryTitle, disabled: primaryDisabled, action: primaryAction)
            .padding(.top, ctaTopSpacing)

            if isEditingExisting { removeReminder.padding(.top, Style.Spacing.x2) }
        }
        .padding(.bottom, sheetBottomInset)
    }

    private var removeReminder: some View {
        Button {
            onRemove()
            onDismiss()
        } label: {
            Text("Remove reminder")
                .font(Style.Typography.face(14, .medium))
                .foregroundStyle(Style.Color.destructive)
                .frame(minHeight: 44)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Permission

    private var permissionBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(permissionRefused ? "Reminder wasn’t set. Notifications are off." : "Notifications are off")
                .font(Style.Typography.face(16, .medium))
                .foregroundColor(Style.Color.primaryText)

            Text("Allow notifications in Settings, then come back to set your reminder.")
                .font(Style.Typography.meta())
                .foregroundColor(Style.Color.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                openSystemSettings()
            } label: {
                Text("Open Settings")
                    .font(Style.Typography.face(14, .medium))
                    .foregroundColor(Style.Color.primaryText)
                    .padding(.horizontal, Style.Spacing.x4)
                    .frame(minHeight: 44)
                    .background(
                        Capsule()
                            .fill(Style.Color.background)
                            .overlay(Capsule().stroke(Style.Color.separator, lineWidth: 1))
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(Style.Spacing.x4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Style.Color.composerBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Style.Color.separator, lineWidth: 1)
                )
        )
        .padding(.horizontal, Style.Layout.entryContentPadding)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Navigation

    /// A quiet crossfade between decisions inside the same sheet.
    private func advance(to next: ReminderFlowStep) {
        withAnimation(.easeOut(duration: 0.2)) {
            step = next
        }
    }

    private func returnToTiming() {
        pastTimeWarning = true
        step = mode == .random ? .choosing : .timing
    }

    private func commit() {
        guard !isSaving else { return }
        isNoteFocused = false
        let target: Date
        if mode == .random {
            // Never regenerated on save — the instant chosen when Random was
            // picked is the one that persists.
            target = ReminderEditing.randomFireAt(
                regenerated: randomFireAt,
                existing: existing?.mode == .random ? existing?.fireAt : nil,
                generate: { ReminderSchedule.randomFireDate(from: Date()) }
            )
        } else {
            target = fireAt
        }
        guard !ReminderSchedule.isInPast(target) else {
            returnToTiming()
            return
        }
        isSaving = true
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let outcome = await onSet(mode, target, trimmed.isEmpty ? nil : trimmed)
            isSaving = false
            switch outcome {
            case .saved:
                onDismiss()
            case .permissionDenied:
                withAnimation(.easeOut(duration: 0.2)) { permissionRefused = true }
            case .timeElapsed:
                returnToTiming()
            case .notConfigured:
                onDismiss()
            }
        }
    }

}

enum EntryPartialSheetMetrics {
    static let bottomInset: CGFloat = 32
}

struct EntryPartialSheet<SheetContent: View>: View {
    var title: String? = nil
    /// Editors with their own scroll view keep the same input mounted when
    /// the keyboard changes the space available to the sheet.
    var contentHandlesScrolling = false
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> SheetContent
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()
                .frame(width: 56, height: 32, alignment: .top)
                .padding(.top, 12)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Dismiss sheet")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onDismiss() }
                .accessibilityIdentifier("sheet-grabber")
                .frame(maxWidth: .infinity)
                .padding(.bottom, -12)

            if let title {
                Text(title)
                    .font(Style.Typography.face(16, .medium))
                    .foregroundColor(Style.Color.primaryText)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, typeSize.isAccessibilitySize ? Style.Spacing.x4 : 56)
                    .frame(minHeight: 24)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 5)
                    .accessibilityAddTraits(.isHeader)
            }

            if contentHandlesScrolling {
                content()
            } else {
                ViewThatFits(in: .vertical) {
                    content().fixedSize(horizontal: false, vertical: true)
                    ScrollView { content() }
                        .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .partialSheetSurface(onDismiss: onDismiss)
    }
}

struct EntryPartialSheetRow<Glyph: View, Trailing: View>: View {
    let title: String
    var role: ButtonRole? = nil
    var stackTrailingAtAccessibilitySize = false
    var showsIcon = true
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let icon: () -> Glyph
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        let foreground = role == .destructive ? Style.Color.destructive : Style.Color.primaryText
        Button(role: role, action: action) {
            HStack(alignment: .center, spacing: Style.Spacing.x3) {
                if showsIcon {
                    icon()
                        .foregroundColor(foreground)
                        .frame(width: Style.Icon.grid, height: Style.Icon.grid)
                        .accessibilityHidden(true)
                }

                if typeSize.isAccessibilitySize && stackTrailingAtAccessibilitySize {
                    VStack(alignment: .leading, spacing: Style.Spacing.base) {
                        rowTitle(foreground)
                        trailing()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    rowTitle(foreground)
                    Spacer(minLength: 0)
                    trailing()
                }
            }
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.vertical, Style.Spacing.x4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func rowTitle(_ foreground: SwiftUI.Color) -> some View {
        Text(title)
            .font(Style.Typography.body())
            .foregroundColor(foreground)
            .lineLimit(typeSize > .large ? nil : 1)
            .fixedSize(horizontal: false, vertical: typeSize > .large)
    }
}

struct EntryPartialSheetPrimary: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Style.Typography.authButton())
                .foregroundColor(disabled ? Style.Color.disabledForeground : Style.Color.composerSendForeground)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Style.Spacing.x2)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 48)
                .background(disabled ? Style.Color.disabledBackground : Style.Color.composerSend, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .padding(.horizontal, Style.Layout.entryContentPadding)
    }
}

struct EntryPartialSheetBack: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Back")
                .font(Style.Typography.face(14, .medium))
                .foregroundColor(Style.Color.secondary)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

# First Experience · Technical discovery

> Historical Build 142 record. The [owner’s 143 amendment](FIRST-EXPERIENCE-REFINEMENT.md) supersedes the illustrated welcome and first capture, explanatory sharing and idle Search copy, ambient settings details and one-time name offer. Use the [current verification record](FIRST-EXPERIENCE-REFINEMENT-VERIFICATION.md) for release evidence.


31 December 2026 · Private engineering record · pre-implementation

## Source and authority

The live Product Vault was readable in Chrome as Markdown Library files. The Pages Space endpoint did not resolve its directory. The five 31 December product records match the local titles, scope and closing sections. The 30 December index, humane brief, technical brief, standards, multiplayer ledger and polish backlog are dated through 129. Their enduring rules stand. The supplied brief adopts FE1–10 and supersedes the prior illustration prohibition only for this work. No P2 experiment. The four retrieval files yield to the later verified behavior where describing implementation. No product decision follows from a prototype or historical film.

Origin retrieval-search-141 at 26a3a34 adds only test and record changes over signed b0c6141. Main is older. Apple Build Uploads showed 1.0 (141) Complete and both groups were listed. Its delivery record, 372 Debug, 371 Release and eight native checks are historical. Preserve the 130–141 receipt, badge, smoothness and retrieval changes. See the engineering guide, ledger, status, infrastructure audit/plan, smoothness audit/verification, retrieval discovery/plan/visual lock/verification and verification README. Local evidence root is /Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence.

## Lifecycle findings

AuthViewModel restores valid sessions locally, falls back only for transport failure and purges on definitive session end. Auth confirmation and last sign-in are distinct server events. A fresh synthetic OTP showed a 3.461 ms gap. Use the first email confirmation transaction only for the current interactive login, suppress on uncertain or restored sessions and after any durable/observed use. Never infer from account age or cached emptiness. No historical lifetime counter exists. The authoritative authorized page and local outbox determine readiness. A missing collection label cannot mean All. FeedTextDraft is a single account draft, whereas replies are parent-keyed and selected collection is a separate control. Preserve the intended target across relaunch and require a deliberate choice if unavailable.

MainAppView owns the single sheet, notification destination and saved invitation. Pending proof is in ThisDeviceOnly Keychain. Deferred pre-acceptance had no viewer binding. Preserve signed-out arrival, bind at evaluation, and clear stale routes at session end. Activity exposure stays 450 ms and visual hold 2,700 ms. Background and hydration never mark read.

The 114 teaser RPC uses multiplayer_label_for, normally the trimmed profile name or Member and six existing characters. Neither client should manufacture a new public identifier. Server returns up to 280 sanitized characters plus possible ellipsis, attachment presence and proxy avatar availability. Web uses initials and the authorized proxy. iOS uses initials and downsamples. No private attachment, comment, address or reminder in preview. No expiry date in preview response. Sender create returns the actual expiry, stored with the operation. Reuse does not renew the 168 hours. Older share_with_email direct grants are distinct from the current invitation delivery handler. No access or membership changes.

ProfileStore’s cached fallback and network-failure behavior cannot establish a missing name. Check only after explicit method selection with a fresh owner and identity read. Guard every later effect against account, LocalStore generation, sheet visibility, entry and current operation. A resumed sheet is inert until another tap. Save confirmed profile changes independently. The owner Markdown read resolves root, commenters, members, collection path and descriptions, then checks again. Never imply a provider request.

## Audit method

The baseline rows below retain each approved audit scenario and test intent. Observations are source-level unless a run is specified. The group contract applies to every row in its section, together with the individual trigger and exit in that row. Quiet preserves ordinary controls. Context ends on completion, cancellation or access loss. State ends with focus, scope or data change. Once retires for that account after deliberate dismissal or competence. Recovery survives a transient notice. Final evidence is recorded separately.


## A · Auth session, keychain proof or installation alert

Return to requested step. Withhold stale routes on definitive invalidation. Focus current field or destination. Preserve policy actions. Evidence requires cold and warm recording plus negative session tests.

### A01 · P0 · First launch, signed out · needs improvement

[AuthView](kebab/kebab/AuthView.swift) · [WelcomeDemoStackView](kebab/kebab/WelcomeDemoStackView.swift)

Native deck shuffles six examples above fixed copy. Replace with a still thread. A fragment is waiting. The promise makes sense, but setup may look long.

**Quiet.** Preserve one Continue with email action. Cold launch → real email field, no carousel, notification request, profile or new preference questions.

### A02 · P0 · Email and code · already correct

[AuthView](kebab/kebab/AuthView.swift) · [AuthViewModel](kebab/kebab/AuthViewModel.swift)

Email → code with resend and different-email routes. They expect a code. Delay, typo or expiry may look like account loss.

**Recovery.** Keep address editable and focus on the failing step. Test wrong address, bad code, resend limit and loss of service → actionable message, no duplicate submission, correct route after success.

### A03 · P0 · Terms, privacy and return · already correct

[AuthView](kebab/kebab/AuthView.swift) · [LegalPolicyView](kebab/kebab/LegalPolicyView.swift) · [SettingsView](kebab/kebab/SettingsView.swift)

Welcome exposes Terms and Privacy, also in Settings. They want to check what they agree to. A detour can lose the pending task.

**Context.** Preserve explicit links and close/back. Open both before sign-in and simulate an unavailable policy → return to the same step with no unintended consent or invitation loss.

### A04 · P0 · Signed-in relaunch · already correct

[AuthViewModel](kebab/kebab/AuthViewModel.swift) · [MainAppView](kebab/kebab/MainAppView.swift) · [FeedStore](kebab/kebab/FeedStore.swift)

Session restoration and owned cached rows can precede refresh. They expect their own work. A white gap or a novice prompt implies loss.

**Quiet.** Restore safe content or the existing loading treatment. Relaunch with warm, cold and offline caches → no welcome flash, other person’s content or onboarding replay.

### A05 · P0 · Pending invitation or exact alert · needs improvement

[kebabApp](kebab/kebab/kebabApp.swift) · [MainAppView](kebab/kebab/MainAppView.swift) · [ActivityPushDelivery](kebab/kebab/ActivityPushDelivery.swift) · [EntryInvitation](kebab/kebab/EntryInvitation.swift)

Slot restores a pending proof. Deferred, unaccepted intent lacks a viewer binding. They came for one specific thing. Signing in may seem to accept it.

**Context.** Restore the pending preview or reauthorized exact target ahead of All. Test signed-out link, stale push and wrong account → never auto-join or reveal a previous viewer’s content.

### A06 · P0 · Expired session or switch · needs improvement

[AuthViewModel](kebab/kebab/AuthViewModel.swift) · [LocalStore](kebab/kebab/LocalStore.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

Session end clears LocalStore generation and drafts. Guard late sheet work and saved invitations. They need to resume. They may assume everything survives switching.

**Recovery.** Use sign-in only when required. Test A → B during a draft, invitation or profile save → dismiss A’s route, isolate any permitted recovery, never replay as B.


## C · Active account, text, staged media and outbox

Restore the editable parent or pending ID. Keep retry available under network loss. Keep text selection, labeled input and send reachable. Evidence requires native input sequence plus queue and relaunch assertions.

### C01 · P0 · Confirmed first empty All · needs improvement

[ScopeFeedView](kebab/kebab/ScopeFeedView.swift) · [AllFeedEmptyStateView](kebab/kebab/AllFeedEmptyStateView.swift) · [FeedStore](kebab/kebab/FeedStore.swift)

New empty result is keyed to hasLoadedOnce. Keyboard obscures the lower line in Capture. They want somewhere to put a thought. A blank page could imply a finished note is necessary.

**State.** Retain “What’s something you’d normally text yourself?” and the composer as the only action. Test a new account → the real field stays reachable, no example is a saved entry.

### C02 · P1 · Empty again · needs improvement

[FeedStore](kebab/kebab/FeedStore.swift) · [ScopeFeedView](kebab/kebab/ScopeFeedView.swift) · [AuthViewModel](kebab/kebab/AuthViewModel.swift)

Same prompt for every empty All. Use first confirmation and demonstrated use. They know how to write. Being welcomed again suggests a reset.

**State.** Use “No entries here” or plain space when returning or history is unknown. Delete or hide the last visible row, reinstall or change accounts → no assumption about deleted, hidden or inaccessible work.

### C03 · P0 · Loading, stale or failed All · needs improvement

[FeedStore](kebab/kebab/FeedStore.swift) · [ScopeFeedView](kebab/kebab/ScopeFeedView.swift)

Empty collection cache can set loaded. Require authoritative page or recovery. They are waiting for work, not looking to learn capture.

**Recovery.** Keep authorized rows if safe. Otherwise use “Couldn’t load entries” and Retry. Simulate slow, failed and recovered loads → no empty question before a conclusive result, no duplicate rows or scroll reset.

### C04 · P0 · First keystroke and unfinished draft · needs improvement

[ComposerView](kebab/kebab/ComposerView.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

Focused prompt collision reproduced. Yield without moving input. They know how to type. They may wonder if a title or category is required.

**Quiet.** Keep the normal field and accessible action name. Type “blue door?” → no title, collection or profile prerequisite. Change focus, expand, background and return → same editable draft and destination, no tip over keyboard.

### C05 · P0 · First submitted entry · already correct

[MainAppView](kebab/kebab/MainAppView.swift) · [FeedViewModel](kebab/kebab/FeedViewModel.swift) · [Outbox](kebab/kebab/Outbox.swift)

Capture passed through process restart. Retire the question only after queueEntry succeeds. They want to know the thought is safe. A moving row alone could imply server sync.

**Quiet.** Use the actual row and existing pending state. Send once and double-tap under latency → one durable entry, no confetti, next-step toolbar or forced scroll. Verify relaunch before counting success.

### C06 · P1 · First link or mixed paste · already correct

[ComposerView](kebab/kebab/ComposerView.swift) · [ComposerDocumentEditor](kebab/kebab/ComposerDocumentEditor.swift) · [SourceCardView](kebab/kebab/SourceCardView.swift)

Native Build 141 paste test reached compact, expanded, comment, edit and nested link targets. They want to keep a source. A delayed card may look like lost text.

**Context.** Preserve the URL or visible source and surrounding words. Paste a URL, then prose containing one, with preview failure → still editable and savable once. Never inspect the clipboard on launch.

### C07 · P0 · First photo, file or pasted image · unverified

[ComposerAttachments](kebab/kebab/ComposerAttachments.swift) · [ComposerPhotoDraft](kebab/kebab/ComposerPhotoDraft.swift) · [ComposerPhotoPreviews](kebab/kebab/ComposerPhotoPreviews.swift)

Plus offers Photos and Files. Import and draft staging are separate from upload. They see a thumbnail. They may think it has already been sent.

**Context.** Keep a removable draft preview. Select, paste, remove, interrupt and relaunch in each supported editor → a staged item stays bound to its draft. A failed import identifies the item and permits retry without losing text.

### C08 · P1 · Camera and picker denial · unverified

[ComposerOptions](kebab/kebab/ComposerOptions.swift) · [ComposerAttachments](kebab/kebab/ComposerAttachments.swift)

Camera availability is checked. System pickers exist. Denied-camera return needs a device check. They intend one capture. They may think broad library access is required.

**Recovery.** Open the chosen system action only. Cancel or deny → preserve draft and offer the existing Photos path or typing. Offer Settings only when it can help. No permissions on opening plus.

### C09 · P1 · First dictation · unverified

[VoiceTranscriber](kebab/kebab/VoiceTranscriber.swift) · [ComposerView](kebab/kebab/ComposerView.swift)

VoiceTranscriber requests microphone and speech access. Composer handles denied and unavailable states. They want spoken words in the draft. A microphone can imply an audio attachment.

**Context.** Label this path “Dictate” where it transcribes. Test each denial, stop and interruption → keep prior text, let them type or review, never auto-post or promise an audio file.

### C10 · P1 · Rich text and expanded editor · already correct

[ComposerDocumentEditor](kebab/kebab/ComposerDocumentEditor.swift) · [EditEntryFullScreenView](kebab/kebab/EditEntryFullScreenView.swift)

Plus offers Rich text where supported. Composer and edit surfaces have separate draft paths. They want room or formatting. Switching may feel like starting over.

**Quiet.** Use existing controls. Expand, paste a photo/link, collapse and cancel editing → preserve original or staged content according to the chosen action. Check top-level, comment and nested reply separately.

### C11 · P0 · Local save fails · already correct

[MainAppView](kebab/kebab/MainAppView.swift) · [Outbox](kebab/kebab/Outbox.swift)

MainAppView reports that the draft remains. They tapped Send but no durable entry exists.

**Recovery.** “Couldn’t save this entry. Your draft is here to try again.” Fail local persistence → no success cue, draft stays editable and a retry creates only one entry.

### C12 · P0 · Locally saved, offline or failed upload · already correct

[FeedViewModel](kebab/kebab/FeedViewModel.swift) · [Outbox](kebab/kebab/Outbox.swift) · [EntryRowActionsHost](kebab/kebab/EntryRowActionsHost.swift)

Entry and comment recovery distinguish local storage and failed sync. Attachment failures can block delivery. They know they wrote it, not whether others can see it.

**Recovery.** “Saved on this device” only after a durable write. Identify a failed attachment and offer Retry. Go offline, relaunch, reconnect twice → one canonical result, no premature delivery claim or silent media loss.

### C13 · P0 · Entry saved, filing failed · already correct

[EntryRowActionsHost](kebab/kebab/EntryRowActionsHost.swift) · [FeedViewModel](kebab/kebab/FeedViewModel.swift)

savedAttachments drives Entry saved with separate Retry and Keep in All. They fear the whole entry failed and may repost.

**Recovery.** “Entry saved. Couldn’t add it to this collection.” Retry only filing or Keep in All → one entry remains in the chosen destination. Never retry the original post.

### C14 · P1 · First long entry and resurface · unverified

[EntryRowView](kebab/kebab/EntryRowView.swift) · [ScopeFeedView](kebab/kebab/ScopeFeedView.swift) · [ResurfaceStore](kebab/kebab/ResurfaceStore.swift)

Anchored Show More, floating Show Less and explicit resurface exist in eligible contexts. They want to read or bring something back. Expanding must not move it in time.

**Quiet.** Label the explicit action by its actual effect. Expand, scroll, open detail and return → no reordering or learning banner. Test explicit resurface separately with the same entry identity and no new-root count.


## L · Current collection graph and authorized membership

Return to selected path. Reject missing targets before queueing. Read full path, selection and commit separately. Evidence requires synthetic parent, child, missing and duplicate tests.

### L01 · P1 · No collections · already correct

[SearchView](kebab/kebab/SearchView.swift) · [CollectionsSheetView](kebab/kebab/CollectionsSheetView.swift)

141 Collections list uses No collections yet and existing creation. They want a place to group related thoughts. They may believe filing is mandatory.

**State.** Use the existing New collection action. No sample folders. Open with no collections → leave without creating and still save in All.

### L02 · P1 · First collection · already correct

[NewCollectionFullScreenView](kebab/kebab/NewCollectionFullScreenView.swift) · [AddToCollectionFullScreenView](kebab/kebab/AddToCollectionFullScreenView.swift)

Name form checks for a usable name. Filing flow selects a newly created destination. They know the folder name. Creation may be confused with moving an item.

**Context.** Use a name field and existing Create. Test whitespace, long text, cancel and retry → creation once. Return to the caller’s selected destination and preserve any separate filing confirmation.

### L03 · P1 · Empty parent · needs improvement

[ScopeFeedView](kebab/kebab/ScopeFeedView.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

One meta line with corner dots. Explain existing-entry filing. They wonder whether the next thought goes here or to All.

**State.** Retain the named destination once. Write in Trips → see one entry in Trips and All. Switching scopes must update the affordance without changing an existing draft’s target silently.

### L04 · P1 · First child and empty child · needs improvement

[CollectionNavBarView](kebab/kebab/CollectionNavBarView.swift) · [CollectionsViewModel](kebab/kebab/CollectionsViewModel.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

scopeDisplayName drops the parent. Restore readable lineage. They know the child name but may lose the parent.

**State.** Keep parent context and full accessible path. Create Trips / Coast then try duplicate Coast → keep input, explain the collision. Post in Coast, switch to All of Trips and back → no sibling filing or permanent child rail.

### L05 · P0 · First filing or move · already correct

[AddToCollectionFullScreenView](kebab/kebab/AddToCollectionFullScreenView.swift) · [CollectionRepository](kebab/kebab/CollectionRepository.swift)

Add to collection has selection, child expansion and No collection. Actions depend on scope and ownership. They want to organize one item. Moving could sound like copying or granting access.

**Context.** Show the selected path and established commit control. File, cancel, unfile, then open metadata → exact destination, no duplicate or access change. Never offer unsupported shared filing.

### L06 · P0 · Removed or unavailable destination · needs improvement

[CollectionsViewModel](kebab/kebab/CollectionsViewModel.swift) · [ScopeFeedView](kebab/kebab/ScopeFeedView.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

A missing scope name can fall through to All. Expose recovery and guard submit. An empty name or empty feed can look like deletion.

**Recovery.** “This collection isn’t available.” Return to All deliberately. Remove a target mid-compose → preserve allowed work and ask before redirecting a save. No stale name or silent move.


## R · Authorized snapshot, workspace and exact IDs

Preserve query and Back anchor. Label incomplete results, evict withdrawn material. Keep keyboard and labels, announce uncertainty with results. Evidence requires 141 signed scenarios, index tests and new empty checks.

### R01 · P1 · Empty Search landing, no history · already correct

[SearchView](kebab/kebab/SearchView.swift) · [RecentSearchesStore](kebab/kebab/RecentSearchesStore.swift)

141 Search leads with Random, Collections and nonempty recent history only. They have a clue. Empty history can be confused with no entries.

**Quiet.** Lead with Search. Omit an empty recents section under the approved design. Clear history on a populated account → entries remain searchable. No dashboard, sample queries from real data or composer conversion.

### R02 · P1 · Confirmed empty searchable archive · missing

[SearchView](kebab/kebab/SearchView.swift) · [SearchCorpusStore](kebab/kebab/SearchCorpusStore.swift)

141 has no independent confirmed-empty archive state. Wait for completed reads. They expect their own material here. The field may appear to search the web.

**State.** “Entries you save will appear here.” Keep Back to the previous writing context. Test genuinely empty, then add a fragment → no lingering message. Never infer emptiness from no history.

### R03 · P0 · First search in a collection · already correct

[SearchView](kebab/kebab/SearchView.swift) · [SearchWorkspace](kebab/kebab/SearchWorkspace.swift)

141 starts in the active scope. Clear scope is explicit. They expect a matching child or parent. A hidden filter can look like missing data.

**Context.** Display the actual scope and Search all where supported. Search Coast for an item in Trips → broadening keeps the clue and removes only the stated constraint. Never label a global search as scoped.

### R04 · P1 · No results, global · needs improvement

[SearchView](kebab/kebab/SearchView.swift) · [SearchWorkspace](kebab/kebab/SearchWorkspace.swift)

141 settled miss offers Random and a fixed suggestion. Keep query and existing choice, tune hint. They may remember the idea rather than exact words. A miss is not proof of deletion.

**State.** “No matches. Try fewer words.” Leave field, focus, edit and clear available. Test slow earlier results after a new query → no stale message. No automatic Random.

### R05 · P1 · Filtered miss or weak match · already correct

[SearchFiltersSheet](kebab/kebab/SearchFiltersSheet.swift) · [SearchView](kebab/kebab/SearchView.swift) · [SearchEngine](kebab/kebab/SearchEngine.swift)

141 Possible matches and Clear filters remain separate from exact hits. A plausible fragment is useful if uncertainty is honest.

**Context.** Offer Clear filters when relevant, otherwise keep weak hits labeled. Test typo, restrictive filter and undo → same query, no relabeling guesses as exact and no filter silently discarded.

### R06 · P0 · Offline, partial or failed search · needs improvement

[SearchCorpusStore](kebab/kebab/SearchCorpusStore.swift) · [SearchView](kebab/kebab/SearchView.swift)

141 distinguishes partial saved results and unavailable search. Suppress final empty claims while stale. They want a local result. An incomplete miss can seem final.

**Recovery.** With a safe subset use “Searching saved entries on this device.” Without one show failure and Retry. Test partial, uncached and reconnect → keep clue, avoid a global negative, remove withdrawn results immediately.

### R07 · P0 · First result or matched reply · already correct

[SearchResultRowView](kebab/kebab/SearchResultRowView.swift) · [SearchWorkspace](kebab/kebab/SearchWorkspace.swift)

141 resolves grouped comments to exact thread IDs and retains anchor. They recognize a line, not a generated title. Opening the root alone can lose it.

**Quiet.** Use the matched excerpt with parent context. Open a nested hit → exact authorized child. Back or swipe → same results, query, filters, position and underlying draft. Test revocation between selection and opening.

### R08 · P1 · Random, zero eligible · needs improvement

[SearchRandomView](kebab/kebab/SearchRandomView.swift) · [SearchCorpusStore](kebab/kebab/SearchCorpusStore.swift)

No entries available conflates incomplete and settled zero. They want a surprise. Missing data may be temporary or restricted.

**State.** Only on a confirmed empty pool, “No entries to revisit yet.” Back to Search. Test zero, loading, filtered and unavailable separately → no false count or invented entries.

### R09 · P1 · Random, one eligible · already correct

[SearchRandomView](kebab/kebab/SearchRandomView.swift) · [ArchiveRandom](kebab/kebab/ArchiveRandom.swift)

141 disables advancement without a distinct candidate. They can revisit one thought but cannot draw another distinct one.

**Context.** Under the coordinated plan show that entry once. “Only one entry to revisit” if another draw is sought. Verify no repeat animation or quota prompt. When a second becomes eligible, allow another draw.

### R10 · P0 · Random, several, failure or interruption · already correct

[SearchRandomView](kebab/kebab/SearchRandomView.swift) · [SearchWorkspace](kebab/kebab/SearchWorkspace.swift) · [ArchiveRandom](kebab/kebab/ArchiveRandom.swift)

141 prepares a replacement in one route. Preserve exact-parent draft and withdrawal. They want to browse deliberately. Viewing should not become resurface or erase a reply.

**Quiet.** Preserve the current authorized item until the next is ready. Test two, three and many, failed load, revoked current and draft in progress → avoid immediate repeats, protect the draft, remove revoked content, one Back to Search.


## T · Authorized root, exact reply, actor and per-viewer state

Return to parent or event. Recheck failed access and guard writes. Keep accessible menu equivalents, source order and focus. Evidence requires thread, reminder, activity assertions and device follow-up.

### T01 · P1 · First personal comment · already correct

[EntryDetailView](kebab/kebab/EntryDetailView.swift) · [ComposerView](kebab/kebab/ComposerView.swift)

Detail has Add comment and a Replies state that waits for data. They want to add context later. “Comment” can sound like it needs someone else.

**Quiet.** Start with the existing input. Test adding “Ask for the window seat” to a personal entry → one child in place, no sharing. Test a shorter self-continuation hint only if users miss this.

### T02 · P0 · First nested reply · already correct

[CommentDetailView](kebab/kebab/CommentDetailView.swift) · [ComposerReplyDraft](kebab/kebab/ComposerReplyDraft.swift)

Comment detail also uses Add comment and a parent-bound draft. They expect to answer a specific thought. Similar text can obscure the target.

**Context.** Preserve visible ancestry and an accessible target name. Start replies to two parents, leave and return → correct independent drafts, exact nesting, no duplicated empty label.

### T03 · P0 · First shared comment · needs improvement

[EntryDetailView](kebab/kebab/EntryDetailView.swift) · [CommentDetailView](kebab/kebab/CommentDetailView.swift) · [ComposerView](kebab/kebab/ComposerView.swift)

Roster is above thread. Add audience at input without moving the keyboard. They may assume a reply is a private note to the owner.

**Context.** If the audience is unclear at focus, use “Everyone in this entry can see your comment.” Use a persistent accessible audience description. Verify with multiple members, keyboard up and revocation before submit → no private-note implication or unauthorized delivery.

### T04 · P1 · First reaction, none present · already correct

[EntryReactions](kebab/kebab/EntryReactions.swift) · [EntryReactionViews](kebab/kebab/EntryReactionViews.swift)

Smile-plus and picker, no empty reaction strip. They want to acknowledge or mark something. A reaction could be mistaken for ranking.

**Quiet.** Use the existing picker and visible selected chip. Test self and another author, root and reply → one toggle per emoji, zero removes, no feed bump, self alert, tip or extra haptic.

### T05 · P1 · First attribution or empty lookup · already correct

[EntryReactionViews](kebab/kebab/EntryReactionViews.swift) · [ContextualSheetStatus](kebab/kebab/ContextualSheetStatus.swift)

Long press and accessible contributor action use protected lookup states. They want to know who reacted. A failed lookup is not zero people.

**Context.** Use the existing named action and loading/retry. Test VoiceOver without long press, rapid removal and access loss → only currently authorized contributors, dismiss back to target.

### T06 · P1 · First shared checklist change · already correct

[SharedChecklist](kebab/kebab/SharedChecklist.swift) · [FeedViewModel](kebab/kebab/FeedViewModel.swift)

Shared checklist mutation can fail. Permission depends on the object. A tick might be mistaken for a private reminder.

**Context.** Describe shared change in the control’s accessible value, with visible context when unclear. Toggle, fail and retry → one permitted change or truthful rollback. No private reminder created.

### T07 · P0 · First reminder · needs improvement

[ReminderSheetView](kebab/kebab/ReminderSheetView.swift) · [ReminderStore](kebab/kebab/ReminderStore.swift)

Optional note lacks privacy context. They want to remember this entry. They may assume note required or shared.

**Context.** Keep presets and “Add a note for later.” Use “Only you can see this reminder” where audience is unclear. Schedule, edit and replace → one valid time, existing indicator, no Activity before due. Do not add to unsupported surfaces.

### T08 · P0 · Permission unknown or denied · needs improvement

[ReminderSheetView](kebab/kebab/ReminderSheetView.swift) · [ReminderNotifications](kebab/kebab/ReminderNotifications.swift)

Permission refusal disables primary with a captured status. Refresh without committing. They may assume the reminder exists despite refusal.

**Recovery.** “Reminder wasn’t set. Notifications are off.” Keep time and note. Deny, return from Settings after time passes → correct time, confirm again, no automatic save or repeated system prompt. Verify actual iOS notification scope.

### T09 · P0 · First reminder due or missed · unverified

[ReminderStore](kebab/kebab/ReminderStore.swift) · [ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift)

Private due occurrence in Activity, separate OS delivery. They want the original context even if the notification vanished.

**Quiet.** Keep clock, private note or preview and exact open. Dismiss OS notice, reconnect after due, reschedule and cancel → no duplicate, obsolete or collaborator event. No delivery promise.

### T10 · P1 · Empty Activity Center · already correct

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift)

Confirmed empty shows “No activity yet.” Pending requests and saved invitations are separate content. They are checking for a reason to return. Empty can be fine.

**State.** Keep that one line. No “invite friends,” sample alert or badge. Check empty, pending-only and all-read with history → history still visible, pending action takes precedence.

### T11 · P0 · Activity unavailable or resolving · already correct

[ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift) · [MultiplayerViews](kebab/kebab/MultiplayerViews.swift)

Skeleton, failure copy and pull-to-refresh exist. They may interpret failure as no response.

**Recovery.** Keep pull-to-refresh and equivalent accessible refresh. Fail and recover while expanded → no permanent refresh bar, lost anchor, fake read, stale private preview or duplicate group.

### T12 · P0 · First real event, group or badge · already correct

[ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift) · [ActivityIconBadge](kebab/kebab/ActivityIconBadge.swift) · [ActivityPushDelivery](kebab/kebab/ActivityPushDelivery.swift)

Authorized receipts drive bell and badge. Joins and replies differ from reactions. They want to know what changed and where. A badge is not a task count.

**Quiet.** Use existing actor, action and exact preview. Open one child and swipe back → same group and position, only eligible exposed receipt clears. Test push delivery alone, self-reaction, join and revoked account.

### T13 · P0 · First pending access decision or private link · already correct

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [MultiplayerRepository](kebab/kebab/MultiplayerRepository.swift)

Access decisions take priority. Ordinary references do not confer permission. A linked thought may look included or a request may seem automatic access.

**Context.** Show generic “Private entry” and Request access only where supported. Test pending, decline and approve → no title, author, media or text before authorization. No repeated requests on retry.


## S · Viewer, owner or valid bounded proof and live server checks

Return to chosen method or authorized target. No implicit delivery, retry by intent. Read actor, scope, then actions. Support escape, keyboard and picker return. Evidence requires native route plus isolated owner, members and outsider contracts.

### S01 · P0 · First owner share · needs improvement

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

Three bare actions. Explain holder access and actual expiry near methods. They want one destination. Email could sound restricted to that address.

**Context.** Keep the real actions. Put a short scope statement adjacent to invitation choices explaining preview, forwarding, expiry and thread access. Open then cancel → no invitation, profile challenge, membership, activity or clipboard write.

### S02 · P1 · Missing name, with or without a photo · missing

[ProfileStore](kebab/kebab/ProfileStore.swift) · [ProfileRepository](kebab/kebab/ProfileRepository.swift) · [MultiplayerViews](kebab/kebab/MultiplayerViews.swift)

No intervention. Reuse the optional Account write. They want a recognizable invitation without completing an account form.

**Once.** On an explicit invitation branch offer “Help them recognize you” and Name or nickname, optional photo, Save and continue, Continue without a name and cancel. Test blank, whitespace and photo only → save or skip resumes the right method, never delivers by itself.

### S03 · P0 · Name present, missing photo, slow lookup or prior skip · needs improvement

[ProfileStore](kebab/kebab/ProfileStore.swift) · [MultiplayerViews](kebab/kebab/MultiplayerViews.swift)

Failed refresh can set hasLoadedIdentity. A cache is insufficient proof. They expect to share immediately. Loading may look like an incomplete profile.

**Quiet.** No photo-only prompt. Test valid nickname, no image, slow or failed lookup and previous decline → no interrupt or fetched email in preview. Keep Edit profile available without adding a warning.

### S04 · P0 · Profile edit interrupted or failed · missing

[AccountPageView](kebab/kebab/AccountPageView.swift) · [ProfileStore](kebab/kebab/ProfileStore.swift) · [MultiplayerViews](kebab/kebab/MultiplayerViews.swift)

No saved share continuation. Keep it inside this sheet, discard late completions. They may think a photo failure lost the invitation or that editing changes this link alone.

**Recovery.** Explain profile-wide identity. Cancel picker → keep name. Fail save → retain fields and allow retry, remove failed image or explicitly continue unchanged. Close mid-save → never reopen a stale share or present false success.

### S05 · P0 · Email invitation · needs improvement

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [EntryInvitation](kebab/kebab/EntryInvitation.swift)

Email form sends reusable capability via explicit Share. Preserve entered address. They expect the named person alone to have access.

**Context.** Preserve recipient, explain forwarding, require Share. Test typo, change of address, double tap, failure and retry → one intended delivery, correct toast, no automatic acceptance or feed move on link creation.

### S06 · P0 · Copy Link · needs improvement

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [EntryInvitation](kebab/kebab/EntryInvitation.swift)

Cached links can copy without fresh authorization. Require owner read and check validity. They want a link to paste. Copying may be confused with sending.

**Context.** If interrupted, restore a labeled Copy Link action. Otherwise keep direct copying. Test expiry, retry and cancel → clipboard changes only on explicit action, “Link copied” only on success, no recipient or join assumed.

### S07 · P0 · Share blocked or authorization changes · needs improvement

[MultiplayerViews](kebab/kebab/MultiplayerViews.swift) · [EntryInvitation](kebab/kebab/EntryInvitation.swift)

Async send lacks presentation fence. Preserve mutation IDs and local retry. They may retry by recreating the whole entry.

**Recovery.** Use current error toast and reachable retry. Missing file → reattach if eligible. Offline → reconnect and retry. Lose access → close safely. Verify no false success, private detail or orphaned operation on another account.

### S08 · P0 · Web invitation, app absent · already correct

[EntryInvitation](kebab/kebab/EntryInvitation.swift)

multiplayer-web/public/assets/invite.js and index.html offer reopen-after-install. No deployment. They want to evaluate and join. A preview can look like full access.

**Context.** Preserve Open in Kebab and install path. Where needed, “After installing, open this link again.” Test installed, fresh install and expired link → no full thread, private media, clipboard sniffing or guaranteed deferred handoff.

### S09 · P0 · In-app invitation before acceptance · needs improvement

[EntryInvitationView](kebab/kebab/EntryInvitationView.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

Bounded inviter and teaser, few details on joining. Add audience consequence. They need to know who invited them and whether they are joining.

**Context.** Keep identity and concise invitation. Explain membership visibility if unclear. Test Not Now and reopen → pending if valid. No profile gate, auto-accept, generic empty All tour or auth paste field.

### S10 · P0 · Accept, already joined or interrupted · needs improvement

[EntryInvitationView](kebab/kebab/EntryInvitationView.swift) · [EntryInvitation](kebab/kebab/EntryInvitation.swift)

Accepted proof resolves exact destination. Fence stale callbacks. They want the specific conversation. They may fear joining twice.

**Recovery.** Distinguish saved intent from confirmed membership. Test lost response, two eligible recipients and an already-joined user → one membership per user, one root, exact arrival, no forced reply.

### S11 · P0 · Expired, revoked, invalid or offline link · needs improvement

[EntryInvitationView](kebab/kebab/EntryInvitationView.swift)

Expired message lacks recovery. Clear previous image and content on new response. They need a path forward without exposing the content.

**Recovery.** Verified expiry → “This invitation has expired. Ask for a new link.” Unknown or revoked → safe unavailable state. Offline → Try Again. Verify stale preview, thumbnails and actions disappear immediately on invalidation.

### S12 · P1 · Participant sheet and attendance · already correct

[DetailHeaderBar](kebab/kebab/DetailHeaderBar.swift) · [MultiplayerRepository](kebab/kebab/MultiplayerRepository.swift)

Shared header links to current authorized participants. They want to know who can read a response. The visible avatar stack may look exhaustive.

**Context.** Keep accessible title, count and roster action. Test overflow, identical initials, unavailable roster and revocation → approved members only, no email fallback or new feed badge.

### S13 · P0 · First Send to AI · needs improvement

[EntryMarkdownExport](kebab/kebab/EntryMarkdownExport.swift) · [FeedViewModel](kebab/kebab/FeedViewModel.swift) · [MultiplayerViews](kebab/kebab/MultiplayerViews.swift)

Preparation precedes native chooser. Add scope beside Send to AI. They may expect an in-app answer or assume only the root leaves.

**Context.** “Share a text copy of this entry and its conversation. You choose where it goes.” Make names and metadata apparent before transfer. Test owner, participant and cancellation → no profile gate, provider call, automatic copy, link or false “sent” claim.

### S14 · P0 · Export unavailable or stale · needs improvement

[EntryMarkdownExport](kebab/kebab/EntryMarkdownExport.swift) · [MainAppView](kebab/kebab/MainAppView.swift)

Fresh fetch and account guards exist. Check final root and active sheet as well. They may assume a partial export was delivered.

**Recovery.** Retain the existing reconnect or unavailable message. Test offline, changed membership, removed reply and switching accounts during preparation → discard stale output, no restricted URLs or cached handoff. Retry requires fresh authorization.


## E · Account generation, authorized local drafts and cleanup

Cancel returns to Settings. Terminal cleanup wins over recovery. Explicit destructive scope and reachable cancel. Evidence requires sign-out recording and disposable account lifecycle tests.

### E01 · P1 · Voluntary profile edit · needs improvement

[AccountPageView](kebab/kebab/AccountPageView.swift) · [ProfileStore](kebab/kebab/ProfileStore.swift)

Account edit can display email as initial. Keep account information separate from shared attribution. They want identity control. Account email may look like a public display name.

**Context.** Explain where name/photo appear, identify account email separately. Save or cancel → verified identity or prior values. No completion meter. Test blank, changed name, removed image and old links.

### E02 · P2 · Appearance, policies and feedback · unverified

[SettingsView](kebab/kebab/SettingsView.swift) · [FeedbackPageView](kebab/kebab/FeedbackPageView.swift)

Menu contains Appearance, Manage account, policies and feedback. They want a setting or help. A tutorial could obscure existing paths.

**Quiet.** Keep the named routes. Verify large text, back, contrast and feedback failure → return without losing work. No new learning center, badges or repeated setup.

### E03 · P0 · Hide, leave or delete · already correct

[EntryRowActionsHost](kebab/kebab/EntryRowActionsHost.swift) · [EntryRepository](kebab/kebab/EntryRepository.swift)

Personal hide, Hide from All, Leave shared entry and author deletion are distinct contextual actions. They want an item out of sight. They may accidentally remove access or affect others.

**Context.** Use precise existing verbs. Explain consequential scope at confirmation. Test with owner and member → hiding is personal, leaving removes membership under policy, author deletion preserves authorized context. Do not promise undo unless available.

### E04 · P0 · Sign out with unsynced work · missing

[SettingsView](kebab/kebab/SettingsView.swift) · [AuthViewModel](kebab/kebab/AuthViewModel.swift) · [Outbox](kebab/kebab/Outbox.swift)

Manage account invokes signOut directly. Cleanup purges local-only work. They expect work to be safe on return. Local-only work may disappear.

**Recovery.** Check the exact cleanup path. If work is at risk, explain before voluntary sign-out and offer Stay signed in to retry. Test pending text, media, reply, clean session and forced invalidation → no silent voluntary loss or weakening of required cleanup.

### E05 · P0 · Delete account · needs improvement

[SettingsView](kebab/kebab/SettingsView.swift) · [AuthViewModel](kebab/kebab/AuthViewModel.swift)

Add guidance-key removal only on successful retirement. They need to understand permanence, including shared context.

**Context.** Preserve cancel and accurate scope based on the live policy. Verify in isolated fixtures only → no revival of deleted profile, draft, badge or hint state. Never use a real account as a test.

## Additional states

X01 · interrupted ownership check while a sheet is exiting. Ignore callbacks before any clipboard, profile or send effect. X02 · inactive account with a deferred bearer invitation. Never surface the previous account’s saved intent. X03 · editor returning to a lapsed reminder after Settings. Retain note and require new confirmation. X04 · saved draft targeting a collection missing after hydration. Keep work recoverable and make redirection explicit.

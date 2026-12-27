# Kebab — discovery and engineering handoff

**December 27, 2026 · Living planning document**

This records the discovery decisions and enhancement backlog for the next phase of Kebab, and separates the imminent App Store release from subsequent engineering. It is not a claim that these features are implemented.

Read [PRODUCT-PHILOSOPHY.md](PRODUCT-PHILOSOPHY.md) before making product or architectural decisions. It extends [FOUNDATION.md](FOUNDATION.md) and [VISUAL-WORLD.md](VISUAL-WORLD.md). The philosophy is intentionally more durable than the sequencing below.

## 1. Current objective: ship the existing single-player product

**Target: an App Store release of Kebab 1.0 during the week beginning December 27, if quality and Apple review allow.**

The immediate priority is the existing iOS experience, not feature expansion. Tonight: audit experience and UI, fix real defects, polish the interactions, and begin App Store preparation. Aim for a tested release candidate and submission early in the week, not on the intended public release date. Apple approval and review timing are not guaranteed.

After submission, work on multiplayer discovery and engineering in a separate branch and non-production backend environment. Do not change production database behavior while the release candidate is being reviewed merely to prepare future features.

### Release engineering checklist

- [ ] Establish a known-good baseline. Pull current main, inspect recent commits, run existing unit tests and build on the supported iOS simulator/device.
- [ ] Test an existing account with substantial data and a fresh account, including onboarding, empty states, accessibility, light/dark appearance, safe areas, keyboard behavior and permission-denied states.
- [ ] Profile cold launch, cached render, scrolling and row identity, image/file loading, rich previews, composer presentation, navigation animations, offline outbox and reconnection. Avoid speculative refactors.
- [ ] Verify create/edit/delete, attachments, comments and nested replies, collections and subcollections, resurfacing, reminders, input formatting, search, history, and deep navigation.
- [ ] Verify retry/error behavior, session boundaries, sign-out/sign-in and account deletion using disposable test data. Protect existing user content and pending work.
- [ ] Prioritize the reciprocal feed-scroll affordance (section 2) if it can be finished and thoroughly verified without destabilizing the release.
- [ ] Patch all release-blocking defects; capture lower-priority issues separately. Retest the candidate after fixes.
- [ ] Confirm the build/version in App Store Connect. The repository was configured for marketing version 1.0, build 94 and iOS 26.2 at discovery time; check live upload history before choosing the next build number. Confirm the chosen minimum OS deliberately.
- [ ] Verify legally appropriate, accurate privacy policy and support pages, accessible functional in-app links, privacy disclosures/labels, relevant permission strings and applicable SDK privacy requirements. In the source inspected, the Terms of Service and Privacy Policy footer in AuthView was underlined text without visible link actions; verify and correct if needed.
- [ ] Confirm a working reviewer login (account-based app) and supply accurate reviewer instructions privately in App Store Connect, never commit credentials or OTP codes. Verify the backend is available for review.
- [ ] Prepare accurate store name/subtitle/description, keywords, screenshots, age rating, support and privacy metadata, and other required App Store Connect fields. Test the submitted build. Do not advertise unshipped multiplayer/web features.
- [ ] Upload the candidate through the existing signing/TestFlight workflow; select the correct build, submit for review, respond to issues, and release when approved.

Reference: [Apple's App Review guidelines](https://developer.apple.com/app-store/review/guidelines/), [submission instructions](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/), and [privacy metadata](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/).

**Release boundary:** do not introduce multiplayer, the web companion, new reaction schema, large-scale component extraction, cross-entry relationships, or a substantial contextual-intelligence rewrite before 1.0. Ship the current product confidently first. If a serious defect remains, move the release date rather than knowingly risk user data.

## 2. Reciprocal feed-scroll restoration

**Candidate for 1.0 if bounded and stable.**

Existing behavior: while browsing older entries, creating or receiving a new entry gives the user an “X new entries” pill at the top of the feed; tapping it jumps to the newest content. The missing reciprocal affordance is a pill above the composer that returns the user to the place they were browsing before jumping.

Desired interaction:
- Capture the visible entry anchor and, where feasible, its viewport offset immediately before jumping to the live edge.
- Present a quiet return-to-position action above the composer after that jump.
- Restore the original browsing context, not an arbitrary raw scroll offset that may change when new entries appear.
- Clear the saved return state when no longer valid or useful; handle a removed anchor, multiple new entries, changing collection scope, paging, and a manual return gracefully. Verify behavior with the current inverted feed.
- Maintain per-scope expectations and never unexpectedly switch collections, reorder data or scroll away from a focused composer.

Relevant source: [ScopeFeedView.swift](kebab/ScopeFeedView.swift), [InvertedFeedScrollView.swift](kebab/InvertedFeedScrollView.swift), [FeedStore.swift](kebab/FeedStore.swift). These are starting points, not a prescribed implementation.

## 3. Multiplayer discovery: highest-priority new product initiative

### Confirmed experience decisions

All is inclusive: personal entries, directly shared entries, shared collection entries, and incoming contributions from chosen collaborators. Personal and shared collections coexist in the existing top navigation. Do not create a separate multiplayer feed or mode. No algorithmic ranking, recommendations, engagement-driven ordering, or public social graph requirements.

An individual standalone entry can be shared directly, without a collection, and remains a persistent canonical object in both participants' feeds. Shared collections are persistent spaces to think together: gift planning, business ideas, links, research, trip planning and conversation. Specific scenarios are illustrative; general collaboration is the feature.

The entry and reply are one content primitive. Comments should be able to grow toward the same capabilities as root entries: rich text, links/previews, images, files, potentially video, references, and reactions. Design the composer to scale from an effortless quick thought to rich contributions across both platforms.

Sharing an entry shares the entire authorized thread: existing and future replies and context. Opening a shared, deeply nested reply lands at that reply with its ancestry available. Linking to a different private thread does NOT share that thread. It yields a neutral private-entry reference and a **Request access** path, without revealing its contents or unrelated metadata.

All participants in a shared thread are equal collaborators initially, including the ability to invite others intentionally; audience expansions are visible. Each author retains exclusive edit and permanent-delete rights to their individual contributions. A removed contribution can leave a minimal “Entry deleted by [name]” placeholder, preserving descendant replies and thread structure, never retaining visible deleted content.

Personal organization and views are independent of anyone else's. Removing a shared entry from my feed is like removing a group text from my inbox; it does not delete the conversation for everyone. Leaving a collaboration is separately meaningful. Resurfacing, pinning, hiding, reminders, muting and personal organization should not mutate another collaborator's experience.

Treat content placement and access independently. Filing a shared entry into my private collection does not reorganize it for someone else. Filing an existing entry into another shared collection does not automatically widen its audience. Unauthorized members see the private reference and can request access; grant access only via an explicit action. Creating a new entry inside a shared collection, by contrast, creates it for that collection's selected audience. Posting from All is private by default, with explicit sharing controls. Replies inherit the thread audience.

### Live feed and Notification Center

Keep the feed chronological. New contributions from other collaborators can appear directly in All as content objects with an excerpt of their originating thread. Clicking such a reply should reveal it in context. Do not bump the entire original root entry to the top automatically. Own replies ordinarily remain in their thread unless deliberately resurfaced, so developing an idea does not fill the user's own feed with self-replies.

Notifications coexist with the feed, serving different intents: the feed shows content; the Notification Center shows activity and navigates to its object. Include invitations, access requests, relevant reply and mention events, membership updates and actionable changes; discover grouping, unread state, per-collection preferences and quiet handling of low-priority events. Muting notifications differs from hiding activity in All. No ranking system.

### Invitations and onboarding

Invited people should open a valid, scoped invite in the browser, see the relevant shared content in a limited read experience before creating an account, and sign up to participate. On mobile web make the App Store download prominent and retain a continue-on-web path. After sign-up or install, restore the exact intended entry/reply/collection where supported, not an unrelated tutorial.

Determine whether links are recipient-bound or forwardable, expiry and revocation, membership creation, secure guest access and prevention of public indexing/content leakage. Friends/relationship management may emerge from direct sharing and invitations; do not force a full social network/friends-list workflow into the first version. Discover whether a lightweight people picker, collaborator list, or later friends list best supports real behavior.

### Technical discovery — inspect before coding

The repository already has a SwiftUI app, Supabase backend, an existing collection-membership table with owner/editor roles, UUID-based entries and comment ancestry, collection-scoped paginated feeds, cached scope stores and an offline outbox. Do not assume the production schema exactly matches the migration files checked into the repo.

Important constraints observed in the repository:
- The current paginated feed and RLS policies explicitly select the signed-in user's entries; the comment count and storage policies also assume ownership. Cross-user authorization and thread-scoped access must be built deliberately. Do not just remove a user-ID filter.
- Current collection-entry uniqueness restricts an entry to one collection. Personal filing needs a different relationship model from shared access.
- Current collection moves check entry ownership and collection owner/editor roles. Review posting into shared collections for atomic creation and intended audience.
- Current comment insertion does not include attachments, even though entries use a shared model. Verify schema, storage authorization, deletion and rendering paths before enabling content parity.
- Some actions (pin, hide, resurfacing, counters) live directly on the existing shared entry row. Separate per-viewer state from canonical shared content.
- Search corpus, recent activity, offline data, local files, notifications, signed asset URLs, exports and account deletion all need permission-aware handling. Consider revocation and cached content as first-class scenarios. Review cascade deletion so a contributor leaving/deleting cannot accidentally erase other contributors' work.

Relevant source: [Entry.swift](kebab/Entry.swift), [EntryRepository.swift](kebab/EntryRepository.swift), [Collection.swift](kebab/Collection.swift), [CollectionRepository.swift](kebab/CollectionRepository.swift), [CollectionFilter.swift](kebab/CollectionFilter.swift), [FeedScope.swift](kebab/FeedScope.swift), [FeedViewModel.swift](kebab/FeedViewModel.swift), [SearchCorpusStore.swift](kebab/SearchCorpusStore.swift), and [Supabase migrations](../supabase/migrations).

Start by documenting actual live schema *through authorized, read-only inspection*, current permission boundaries, a proposed actor/action/audience matrix, API and content contract, migration and rollback strategy, and adversarial access tests (uninvited participant, revoked member, inaccessible linked object, attachments, notification/deep-link/cache leakage, deletion with descendants, and preservation of existing private content). Work on an isolated development backend/branch. Never weaken production authorization to make a prototype work.

## 4. Web companion — co-priority with multiplayer

The companion should feel like Kebab, not a second notes product. Mobile excels at spontaneous capture and consumption; web should make long-form writing, research, organizing and developing captured fragments feel excellent.

Preserve the same canonical entry/reply identity, content semantics, thread navigation and authorization. A thought captured on iOS can be edited into a long-form journal entry on the web and read/commented on later on iOS. Explore continuous, context-specific drafts with explicit conflict handling. Design web layouts around desktop space and keyboard interaction rather than mechanically mirroring iOS.

The shared content/audience contract must precede architecture choices that would lock either platform into a conflicting model. Scope a minimal web MVP (auth, read, compose, edit, thread, collection, search/retrieval as appropriate) separately from a fuller desktop writing experience. Guest invitation viewing and the App Store CTA are part of the cross-platform project.

## 5. Reactions — small interaction, high value (post-1.0)

Explore retiring the current fire action in favor of expressive emoji reactions on both entries and comments, both single-player and multiplayer. A person can select multiple distinct emoji. Tapping an emoji already displayed adds that person's reaction if absent or toggles their own reaction off if present; other participants' reactions do not change. Show count per emoji and let a user long-press to see who reacted (with an accessible non-gesture alternative).

In single-player, reactions can express appreciation or meaning to one's own captured thoughts. In multiplayer, they provide a lighter response than typing a comment. Do not make them a popularity score, ranking input or automatic resurfacing mechanism.

Open: picker and default presentation, compact action-row placement, identity list behavior, notifications and batching, personal versus shared reaction semantics upon sharing, legacy fire migration/retirement. Preserve legacy data; do not manufacture individual actor identities from aggregate counts. Current action surface: [EntryRootActionRow.swift](kebab/EntryRootActionRow.swift).

## 6. Remaining discovery backlog

**Contextual actions/intelligence.** Detect date/time expressions in entry text (e.g., “send Jon a birthday text on 12/26/26”) and indicate actionable spans with a dashed underline. Tapping a date opens existing reminder bottom-sheet actions with inferred information prefilled for confirmation. Begin with predictable detection; ambiguous dates, locale/timezone and explicit confirmation are important. Do not silently create reminders. Later explore other meaningful content-derived actions.

**Bulk actions and combining.** The maker has multiple related entries and wants to act on them together. Discover selection UX and useful bulk operations. Explore creating a new synthesized entry referencing existing entries, rather than destructive concatenation. Determine collection placement, shared permissions, ordering and undo. The exact desired combination mechanics are not yet decided.

**Internal linking.** Let root entries and deeply nested replies reference other roots or replies. Preserve stable target identity, contextual navigation, return-to-origin behavior, and possibly backlinks. Treat inaccessible targets as private references; never grant access by linking. Inline link picker (perhaps a keyboard trigger) is an exploration, not a committed UI.

**Search and history.** Audit existing search and recent activity both now for 1.0 and again for multiplayer. Test root/reply retrieval, collection context, filter relevance, deep navigation, history restoration, and access boundaries so authorized shared material integrates with the same retrieval experience.

**Adaptive composer and onboarding.** Revisit context/audience, attachment toolset, rich text, action discovery, expansion, and future cross-device drafts. For a fresh organic user, retain the existing welcome demo and first-run empty-state approach; avoid mandatory carousel onboarding. Develop a lightweight behavioral product-literacy model that introduces guidance just when relevant, remembers discovery/dismissal, stops once understood, and can introduce new features contextually. A mature experience becomes quieter. Current starting point: [AuthView.swift](kebab/AuthView.swift), [WelcomeDemoStackView.swift](kebab/WelcomeDemoStackView.swift), [AllFeedEmptyStateView.swift](kebab/AllFeedEmptyStateView.swift). Do not block 1.0 on the complete adaptive system.

**Component library (incremental, later).** Extract proven components from the current UI and [Style.swift](kebab/Style.swift), not a speculative visual redesign. Establish shared tokens/semantics and platform-appropriate implementations, including composer, entries/replies, thread rails, collection navigation, cards, sheets, reaction actions, notifications, states and motion. Include accessibility and interaction contracts. Use component work to support features, not to delay shipping.

## 7. How to resume work with a coding agent

First read the philosophy and this handoff, then inspect current repository state. Do not infer that a proposed behavior exists in production just because it is documented. For the immediate sprint, start with a read-only, evidence-driven iOS experience/performance audit and identify severity-ranked release blockers. Agree on a narrowly scoped patch plan, implement and test it, and prepare the App Store candidate. Keep the future backlog intact.

Once 1.0 is submitted, initiate multiplayer discovery using section 3. Produce a concrete design/architecture proposal and acceptance tests before migrating real data. The web, reaction and component-library discoveries should build on that foundation rather than inventing separate models.

**The product decisions are durable; the backlog, implementation choices and sequencing can evolve.**

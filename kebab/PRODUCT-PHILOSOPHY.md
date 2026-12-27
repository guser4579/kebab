# kebab — product philosophy

**Product doctrine and decision framework · December 2026**

Living document. This is a companion to [FOUNDATION.md](FOUNDATION.md) (product, brand and go-to-market doctrine) and [VISUAL-WORLD.md](VISUAL-WORLD.md) (art direction). It translates the foundation into the next phase of the product: connected thinking, multiplayer, and a web companion. It records agreed product principles and discovery directions, not a claim that these features have shipped or a final technical specification.

## 01 · Why Kebab exists

People will continue to need places to think.

Kebab began with a familiar behavior: texting yourself something you do not want to lose. It takes the ease and aliveness of a conversation and gives it the permanence of a notebook. A thought can be discharged now and retrieved, understood, or developed later, with its meaning intact.

Kebab is a conversation built to be kept.

Its purpose is not to turn people into better organizers, maximize productivity, accumulate engagement, or replace every tool they use. It is a thoughtful place to catch what they notice, develop what they think, connect what matters, and invite people into the things they care about.

**Capture without friction. Develop without arbitrary constraints. Collaborate without sacrificing autonomy. Organize without exposing private content. Guide without interrupting.**

## 02 · Chosen, not ambient

The line Kebab draws is not private versus social. It is chosen versus ambient.

Other people make Kebab more valuable when they are intentionally invited into a thought or space. Their activity belongs in the product; uninvited activity does not. No recommendation feed, algorithmic ranking, trending content, follower-based distribution, or engagement-maximizing mechanics. Kebab is not a public social network.

A person's private thoughts, an article shared by a friend, a gift idea, and a long-running business discussion can coexist. They do not need separate products, modes, or identities. What matters is that the people, content, and audiences are chosen.

Attention is a scarce resource. Every feature must earn its place by protecting attention, making capture easier, making retrieval better, or making deliberate collaboration more useful.

## 03 · The entry is the primitive; the thread is the unit of collaboration

An entry is not a finished document. It is a living object that can start as a fragment and become more valuable with time, attention, and participation.

An entry and a comment are fundamentally the same kind of content. Their relationship and position in a thread determine how they are presented, not what they are inherently capable of doing. A valuable insight five replies deep deserves the same ability to carry context as the initial thought.

Aim for content and action parity across root entries and replies: text, rich text, links and previews, images, attachments, references, and eventually other supported media (including video, subject to discovery). Do not assume a reply is disposable or less important than its ancestor.

Threads preserve the originating thought, intermediate ancestry, and subsequent discussion. A deep link to a comment should land at that comment with its surrounding context available, not strand the reader on an isolated fragment.

An entry may be captured on a phone, developed privately, expanded into long-form writing on the web, shared with someone, revisited months later, and referenced from other ideas. These are phases in the life of the same object, not reasons to duplicate or fork it.

## 04 · One canonical conversation, independent experiences

Multiplayer is not a separate mode. A shared entry or collection should feel like the same Kebab with more people in it.

Sharing a standalone entry creates a persistent collaborative thread that appears in the recipient's All feed without requiring a collection. Sharing an entry or a reply includes the thread's existing context and future contributions. Sharing a deep reply can anchor the recipient at that reply while retaining access to the authorized thread. The same underlying content is available to authorized collaborators on mobile and web.

The initial collaboration model is equal participation. Collaborators can contribute, reply, react, and invite others. Audience expansion must be explicit and visible to existing participants; joining a conversation is not consent to silently broaden its audience.

**Collective ownership of the conversation. Individual ownership of contributions. Individual control over the experience.**

A contributor alone can edit or permanently delete their authored content. When a contribution is deleted, the content is removed, but a minimal contextual placeholder (e.g., “Entry deleted by Sean”) can preserve the thread's structure and its descendant replies. The placeholder must not disclose the deleted content or attachments. Whole-thread and account-deletion edge cases require explicit discovery; one person's departure must not casually destroy another person's contributions.

Personal actions should not affect another person's experience. Pinning, hiding, resurfacing, reminders, notification preferences, and personal organization should be independent. Removing a shared entry from my feed should not remove it from anyone else's feed or silently revoke their access. Removing it from my feed, leaving a collaboration, and deleting my own authored content are distinct actions with distinct consequences.

## 05 · Audience is independent of organization

Every entry is private by default. A new root entry created from All is private unless the user chooses an audience. Creating an entry in a shared collection establishes that collection's audience at creation, with a clear indication of who can see it. Replies inherit the thread's audience.

Collection membership and permission to view content are independent. A person should be able to organize the same accessible entry in their own collection without rearranging it for anyone else. Adding an existing entry to another collection should not implicitly grant its members access. When broader access is intended, the user must explicitly share it with the additional audience.

An entry or comment can reference another entry or comment without granting access to the referenced object. An unauthorized reader sees a neutral private-entry reference and a path to request access, never a leaked title, excerpt, image, attachment, thread ancestry, or other private content. An access request does not grant access until approved by the appropriate authorized collaborator. Granting access to one thread does not grant access to everything it links to.

Sharing controls must communicate the actual scope of a change: who can see the object, whether existing context becomes visible, and who will receive future activity. Simple, equal collaboration should not come at the expense of intentional privacy.

These guarantees apply across feeds, search, history, notifications, previews, attachments, caches, deep links, and exports, not just the entry screen. The backend must enforce them; hiding a control in the UI is not sufficient.

## 06 · A living, chronological feed

All means everything I have chosen to capture or participate in and am authorized to see. Private entries, directly shared entries, and entries from shared collections coexist in one feed. Shared collections live alongside personal collections in the existing navigation, rather than in a separate multiplayer destination.

The feed is chronological, never algorithmic. Intentional resurfacing is a personal action, not a popularity signal.

When a collaborator posts a new reply to an older entry, surface that new contribution in the appropriate feed with a concise reference to its originating context. Opening it should reveal the thread at that reply. Do not automatically move the entire old root entry to the top merely because it gained a reply. A user's own replies generally stay within the thread unless deliberately resurfaced; a person developing an idea should not inadvertently flood their own All feed.

The feed is content-centric: what people are thinking. The Notification Center is activity-centric: what has happened and what may require attention. New thoughts and relevant incoming replies belong in the living feed. Invitations, access requests, membership changes, direct replies, mentions, and other actionable events can be discoverable in notifications without becoming feed clutter.

Unread state, notification preferences, and muting are personal. Muting notifications and hiding activity from All are separate choices. Discover precise grouping, unread semantics, ordering and older-history behavior without introducing an algorithm or silently dropping accessible content.

## 07 · The composer is an adaptive instrument

Capture must remain the lowest-friction thing Kebab does. The composer is a foundational component, not a feature-specific form.

Use the same conceptual composer for root entries and replies, on mobile and web. It knows where the user is composing, what they are replying to, who the audience is, and which actions are relevant. The audience should be unmistakable without turning capture into an audience-selection ritual.

Keep the default state lightweight. Reveal richer writing, attachments, formatting, links, references, and other actions as needed. An expanded or full-screen writing environment should feel like a continuation of the same composer. Explore persistent, context-specific drafts across devices, with safe conflict handling and no accidental transmission.

The goal is to make a fleeting thought as easy to capture as a text message while allowing that same thought to become a fully developed piece of writing.

## 08 · One product, two complementary surfaces

Mobile is the natural place for spontaneous capture, reading, revisiting, sharing, and conversation. Web is a natural place to develop, synthesize, organize, research, and write at length.

The web companion is not a pixel-for-pixel iOS port, nor a separate notes product. Both platforms share the underlying entry and thread semantics, audience rules, content format, and visual language. Each should take advantage of its own interaction model and available space.

A user should be able to capture a fragment on iOS, expand that same object into a journal entry on the web, and read or comment on it later on iOS. Edits, shared activity, drafts where supported, and access changes should reconcile predictably. Offline behavior, synchronization and conflict resolution must protect the user's work.

Multiplayer and web are the two high-value directions for the next phase. Discover the shared object and permission model early so neither platform commits to an incompatible foundation.

## 09 · Let people discover Kebab in the moment

An invitation is a meaningful reason to use the product, not a generic acquisition funnel. A valid invitation should open directly to the shared entry or collection in a browser, with limited read access scoped to the invitation. Account creation is required to participate. On mobile, make the App Store download prominent; keep a clear web path so installing is an invitation, not a prerequisite to experiencing value.

Invitation links need limited scope, expiration/revocation behavior, and intentional access semantics. The exact distinction between recipient-bound invitations and forwardable links is a discovery decision. Invited material must not be indexed publicly or expose unrelated private content. After sign-up or installation, restore the intended context as seamlessly as the platform allows.

For users arriving organically, no mandatory onboarding carousel. The existing welcome demonstration and thoughtful first-run empty state are the starting point. The first meaningful action is capturing something real, not completing a tutorial.

Kebab should maintain a lightweight understanding of which capabilities a person has already discovered. A successfully used feature is not something they need to be taught again. Contextual guidance should be relevant to the current moment, dismissible, infrequent, and retired once understood or dismissed. Synchronize this product-literacy state across devices where appropriate, while respecting platform-specific interactions. New features may earn a contextual introduction.

The empty feed can ask, “What's something you'd normally text yourself?” A person who has accumulated thoughts might discover collections; a person opening a thread might discover how to develop a thought by replying; a detected date might reveal reminders. These are examples, not a mandatory sequence.

**A mature user's experience should be quieter than a new user's experience.** This is how Kebab grows capabilities without growing noise.

## 10 · Reactions express meaning, not popularity

A thought may warrant a response that does not require a comment. This is useful alone as well as with other people: appreciation, surprise, curiosity, recognition, or an indication that something mattered.

Explore replacing the existing fire action with contextual emoji reactions. The proposed behavior is that a person can select multiple distinct emoji on an entry or reply, tap an existing reaction to add or remove their own instance, and inspect who contributed each emoji through a long press or an equally accessible interaction. For a given emoji, a person contributes at most one active reaction; toggling a reaction must not mutate anyone else's. Counts reflect distinct contributors for that emoji in the authorized thread. In single-player, reacting to one's own entries must remain useful.

These are expressive affordances attached to an object, not engagement scores. Do not rank feed items, recommend content, or gamify participation based on reactions. A reaction should not automatically resurface an entry. Design the notification policy to avoid a stream of low-value alerts. The exact picker, placement, animation, emoji set, accessibility interaction, and treatment of legacy fire counts are discovery topics. Preserve existing data until an intentional migration strategy is established.

## 11 · Connected thinking and quiet intelligence

Related thoughts should be easy to bring together without destroying the originals. Explore bulk actions, selecting several entries, creating a new synthesis that references its sources, and linking specific entries or replies. Distinguish relationships from collection organization and permission grants. Preserve stable identities and original context; avoid making a destructive merge the default.

Contextual intelligence should quietly make content useful. A date or time inside an entry could receive a subtle, dashed underline; tapping it opens existing reminder actions with an inferred date filled in for explicit confirmation. Recognizing dates and links need not require a generative model. Do not silently create reminders, change an audience, or generate content on behalf of the user.

Search and history are essential to retrieval. Audit their relevance, scope filtering, deep-thread navigation, state restoration and accessible content boundaries. The feeling of “I did write that down” matters as much as the initial capture.

## 12 · Craft, consistency and the component library

The existing Kebab interface is the source of design learning. Develop a reusable component library from real product surfaces instead of starting a speculative redesign or generic design system.

Use the existing visual doctrine and live design tokens as references; reconcile differences deliberately. Inventory, extract, document, and standardize repeated patterns starting with the composer, entry/reply rendering, thread context, collection navigation, attachment cards, menus, sheets, action rows, reactions, notifications, empty states, and contextual guidance. Build platform-native implementations around shared semantic contracts rather than assuming identical code or pixel geometry everywhere.

Document anatomy, variants, state transitions, spacing, typography, color semantics, accessibility, motion, loading, failure, empty, offline, and permission states. Treat accessibility and responsiveness as part of craft, not polish added afterward. Preserve the product's visual restraint and personality while making build quality consistent across surfaces.

A component library should accelerate high-quality implementation. It should not become a separate redesign project or a prerequisite that delays learning from the product.

## 13 · Product quality is a feature

Kebab should feel durable, immediate, and calm. Invest in iOS performance, native interaction quality, fast cached startup, feed and media rendering, reliable optimistic updates and outbox reconciliation, search, history, and navigation continuity. Profile and test rather than guessing where performance work is needed.

Preserve a user's place in the feed. Extend the existing new-entry jump affordance with a reciprocal return-to-previous-position action that restores the entry and viewport anchor rather than relying only on a raw scroll offset. Make entering a thread, following a reference, and returning predictable.

Do not make the user manage synchronization, repair failed states, or lose their thinking through avoidable data loss. The archive is never hostage: the existing foundation's access and export doctrine remains intact.

## 14 · Discovery and sequencing

Treat these as directions to validate, not a commitment to ship everything at once.

**iOS polish and launch readiness:** audit performance and UX, fix scroll return, audit search/history, protect existing capture flows, and prepare the current app for a public App Store release rather than waiting for multiplayer to be complete.

**Multiplayer and the web companion:** resolve shared entry identity, membership, audiences, nested context, personal organization, personal state, reactions, notifications, invitation onboarding, authorization and revocation. Then deliver a coherent cross-platform experience in bounded increments.

**Connected thinking and intelligence:** discover cross-entry references, bulk selection and synthesis, contextual date actions, and any deeper retrieval or resurfacing improvements. Use real behavior to decide what deserves additional complexity.

**Design-system evolution:** extract and document proven components alongside product implementation. Keep feature discoveries and technical specifications separate from this enduring doctrine.

User testing remains essential. This philosophy comes from product discovery with the maker, not from completed research validating each proposed interaction.

## 15 · Standing decision tests

Before adding or redesigning anything, ask:

- Does this preserve the capture moment, or create a decision before a thought can be saved?
- Does it help someone develop or retrieve a thought, rather than optimize a vanity metric?
- Is the audience explicit? Can this action unexpectedly grant access to unrelated content?
- Does this preserve individual authorship and the autonomy of other collaborators?
- Does it increase meaningful context without creating ambient noise?
- Is the interaction consistent with entry/reply parity and the canonical thread?
- Can mobile and web express the same intent in platform-appropriate ways?
- Does the product guide only where useful, and then become quieter?
- Does it preserve what the user has already captured and keep the archive accessible?

When a feature conflicts with these principles, rethink the feature before relaxing the principle.

**Kebab is not designed to keep people in Kebab. It is designed to help people keep what matters.**

# Retrieval and Search visual direction

## Gate and governing reference

Build 140 is the visual reference for the native application. The approved
[Retrieval and Search PRD](/Users/seanforquer/Desktop/kebab-assets/Kebab-Retrieval-and-Search-PRD.md)
governs behavior. The current [engineering and design registry](KEBAB-ENGINEERING-GUIDE.md#ui-and-motion-registry),
[larger-text rules](KEBAB-ENGINEERING-GUIDE.md#larger-text-and-aligned-controls),
[motion and haptic rules](INFRASTRUCTURE-PLAN.md#motion-and-haptic-rules),
[decision ledger](MULTIPLAYER-DECISION-LEDGER.md) and
[Build 140 layout audit](SMOOTHNESS-AUDIT.md) govern the native presentation.
The separately titled Design and Interaction Standards file was unavailable
after checking the local product files, project mirrors and connected Drive.
The repository registry and current native captures supply the corresponding
component rules. This document is a gate for source changes on this feature.

## Current Kebab audit

| Build 140 screen or pattern | Observation and design consequence |
| --- | --- |
| Search landing and keyboard | The chevron and pill already put text input in a clear top rail. The Explore grid introduces multiple saturated surfaces and sends attention away from the field. Keep the rail and replace the grid with two quiet navigation rows. The keyboard should keep its native transition and the header should hold its location. [Landing](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-search-landing.png) · [Active query](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-search-active.png) |
| Search result | The full-width hairline and uninterrupted canvas work well. The body begins at the established inset. The fixture's single known match shows how little furniture recognition needs. Add byline and source only where they aid recognition. [Active query](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-search-active.png) |
| Collection navigation and picker | The underline establishes hierarchy without another pill row. The selector shows long names as text and uses one checkmark for current choice. Preserve the hint of structure, the compact list and the existing shared sheet. [Collection selector](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-collection-sheet.png) |
| Shared thread and exact focus | Normal shared detail centers the avatar stack and byline on the same horizontal rail. The reading column and actions stay independent of the bottom composer. Exact Activity navigation shows the actual nested reply in that same thread. Reuse the ordinary destination. [Dark shared thread](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-thread-dark.png) · [Exact focused reply](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-exact-reply.png) |
| Activity Center at Accessibility Large | Names, dates and the action can wrap independently. The left access/dot/identity rail and reading hierarchy persist at the small width. Use that flexibility for result summaries with fewer competing controls. [SE Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/140-accessibility-activity.png) |

## Refero research and what carries forward

The initial gate used the public Refero iOS screenshot grids through their
app and pattern filters. Some screens in those grids required sign-in.
The additional connected review below used the Refero MCP screen images
and flow details once the connector was available. The two Refero Styles
resources are web references used for restraint and visual hierarchy.

| Reference reviewed | Trait to carry into Kebab | Trait to reject |
| --- | --- | --- |
| Notion search and move-to-page previews | Keep a persistent field, a recognizable best-match excerpt and brief location context. An empty result leaves the editable clue where it was. [Notion searching on Refero](https://refero.design/apps/search?app_id%5Bid%5D%5B%5D=64&design_patterns%5Bid%5D%5B%5D=192) | Workspace controls, document icons on every result, heavy emphasis on artificial titles, and requiring a user to visit deleted items to recover from a miss. |
| Bear focus, zero results and highlighted note previews | Use meaningful source lines and the existing weight-only inline highlighting. Keep the result legible above the keyboard. Bear's broader restrained palette is a useful cue for keeping the screen in one material. [Highlighted results](https://refero.design/screens/5c6371b9-e683-4660-8c74-651007f0a469) · [Bear on Refero Styles](https://styles.refero.design/style/4afe77ff-e7fa-41d8-96d6-ce8cdc159f97) | Yellow match paint, bear artwork, a floating create action over Search, and tag syntax as a prerequisite. |
| Reeder search previews | Let an uneven text excerpt and a fixed trailing thumbnail coexist. Keep source, time and description recognizable. [Reeder result](https://refero.design/screens/d787199d-6f4c-427f-9759-5b52f7b0aefc) | Empty canvas as the sole failure cue, generic source branding and a dense icon rail. |
| Matter Queue sort and filters | Progressive scope controls reveal deeper choices on demand. The saved list remains visible underneath, and its chosen sort is easy to identify and clear. [Filter menu](https://refero.design/screens/c5d950d3-3556-4192-bc39-82cb2b82106d) · [Applied sort](https://refero.design/screens/8392ba00-555a-4c1b-b750-67fb4b789805) | Stacked floating menus, colorful topic labels, repeated toolbar buttons and shuffle as one of several hidden sorting modes. |
| PocketShelf glossary list and sort picker | Clear sort names and immediate checkmark feedback over a readable archive. Keep each item's own real wording visible. [PocketShelf sort preview](https://refero.design/screens/90cbb4de-f668-49ad-a3d6-02be4c8db2db) | Oversized decorative title, an icon taxonomy and a popover that covers the search field. |
| Google Maps save-to-list previews | Distinguish a list destination from its saved item and make selected state explicit. Keep a collection's own label. [Saved list selector](https://refero.design/screens/5ab056fe-a44b-41ba-9fb5-47deb3cb6eb5) | Counts, public-place visuals, creation inside Search filters and a row full of parallel actions. |
| ElevenReader Voices and Soundscapes browse/filter previews | One contextual surface, immediate selection state and clear reset/apply actions. Treat Browse as an explicit intent with its own way out. These are the public browse previews. [Browse and filtering on Refero](https://refero.design/apps/search?app_id%5Bid%5D%5B%5D=242&design_patterns%5Bid%5D%5B%5D=111) | Category carousels, artwork, trending zones, voice-style capsules and recommendation shelves. |
| Readwise Reader | Maintain a readable offline fallback and make an incomplete archive distinguishable from genuine zero results. Its Refero Style reinforces restrained emphasis. Refero did not surface a matching Reader iOS app in the public picker. The actual search and offline workflow came from Readwise's mobile documentation. [Refero Styles](https://styles.refero.design/style/34c8dbee-f5d9-4495-a0e0-a25c6ca4b95b) · [Reader mobile search](https://docs.readwise.io/reader/docs/faqs/searching) | A cloud-mode switch, editorial web fonts, AI suggestions above source material and reader-specific progress or activity. |

The connected review reinforced four decisions. Granola's four-step notes
flow keeps the field usable during a miss and gives the matching words
visual priority when the clue changes. Matter's Archive aligns title and
source on one reading edge. ElevenReader's dark Saved screen keeps the
byline below the title on every row. Google Maps Saved makes each list name
an independent destination. In Kebab, keep those relationships with smaller
optional thumbnails, one line of source context and a dedicated collection
destination. Leave out the branding tiles, reading-progress metrics,
colored tags and repeated management controls.
[Granola Search](https://refero.design/flows/14168) · [Matter Archive](https://refero.design/screens/0ced8414-ca76-4b35-8da9-dda03c6a91b0) · [ElevenReader Saved](https://refero.design/screens/f0d98440-46f9-4af6-9be9-a4858bb010c1) · [Google Maps Saved](https://refero.design/screens/7d12720e-6049-481a-90e2-9ec0c9bd5666)

## Native reference lock

The leading direction is **a quiet archive with a clear reading line**. Kebab
owns the bone and ink adaptive canvas, Inter typography, flat row boundaries,
existing Back/field relationship, and muted context. Search precision appears
through real source text, not badges or cards. Use the existing subdued
surface and action roles from these Kebab primitives.

| State | Composition and interaction |
| --- | --- |
| Search landing | The single filled surface is the established Search field beside Back. Beneath it, use two full-width transparent navigation rows for Random and Collections with Kebab line glyphs and restrained chevrons. Recent searches appear only with content and can be removed individually or cleared. Preserve negative space. Keep the composer on its own prior screen. |
| Active search | Keep the header fixed as the keyboard animates. A low-chrome line below it shows the current full-scope label or collection, and a Filters action. With active refinements, surface a compact, removable summary or one Reset control without a new rail of decorative pills. Query text and clear affordance stay readable at Accessibility Large. |
| Matches | One root group per thought. Let the strongest source excerpt lead. Use body type with the existing weight-only match highlighting, subordinate byline, and real collection path/source label. Group boundaries use a hairline. Keep any snapshot thumbnail in the existing 40pt tile. Links or photos can keep their known preview slot while loading. Collection destinations use a folder and chevron, separate from source excerpts. |
| Exact comment | Put the matched reply first in the reading rail and show the parent's real opening line as secondary context. Give additional exact targets a quiet disclosure inside the same group. Each excerpt has its own labeled tap target. Reuse the authorized focused thread, spine, visible reply semantics and normal Back. |
| Filters | Put the common scope, content and sort choices near the top of an `EntryPartialSheet`. Keep authors/participants and time below them within one scrollable surface. Checkmarks, names and explicit clearing carry state. Apply through the existing primary sheet action. Use one surface with Kebab's existing material, contour and gesture. |
| Zero, weak and offline | Keep the clue visible. A short nearby state and a useful correction, shorter clue, editable filter or explicit Random action provide a way forward. Distinguish a failed or partial sync from a confirmed empty result. Preserve a structured two-line loading rhythm for a cold query, and current authorized content for background revalidation. |
| Random | One ordinary Entry or focused-comment detail inside one route, with the existing Back and a compact neutral next action in the header. Keep the previous entry and its controls visible through preparation, then replace the complete content as a unit. The existing collection/byline gives context. A Random draw creates no feed action, volume, progress bar, flourish or haptic. |

### Component and token mapping

- Use `Style.Color.background`, `primaryText`, `secondary`, `tertiary`,
  `separator`, `elevatedSurface` and the native selected/action roles.
  `linkAccent` remains a low-frequency interactive emphasis. Preserve the
  distinct Activity dot and reminder roles.
- Use `Style.Typography.body`, `meta` and the native header role. Keep the
  same author-first logic for identity and the existing relative timestamp
  formatter. Respect Inter and the current semantic weight. The actual source
  text represents untitled entries.
- Align headers and result text to the existing 16pt `entryContentPadding`.
  Use the 4pt grid, with 8–12pt internal gaps, and typical 16pt row spacing.
  Keep 44pt minimum interactive hit areas with the shared optical icon grid.
  Reuse `Icon` assets for magnifier, folder, existing Random and Back. A small
  glyph stays visually small inside a generous target.
- Reuse `SearchHeaderView`, `SearchSnippetView`, `JournalThumbnail`,
  `DetailHeaderBar`, `BackChevronButton`, `PopGestureEnabler`,
  `EntryPartialSheet` and shared primary sheet action. The shared backdrop,
  edge geometry and one entrance haptic remain supplied by the sheet presenter.
  `Style.Animation` supplies the existing motion roles. Keep regular native
  push/pop for Search and exact content, and a brief quiet replacement for
  Random. Reduce Motion uses immediate content replacement and the existing
  accessible sheet entrance.
- Artwork, promotional typography, chip carousels, illustration, secondary
  raised panels, generic blue tiles, flash, bounce, slot-machine motion,
  scores, popularity and promoted content have no role in these screens.

## Visual acceptance and accessibility

Capture the same synthetic data on an iPhone 17 and an iPhone SE. Record
idle Search, focused keyboard, exact and related matches, expanded grouped
comments and their destination/return, scoped collection, filter entrance/
scroll/apply/clear/dismiss, zero match recovery, offline and retry,
Random first draw/next/Back, and authority loss. Include the query, top rail,
keyboard and bottom safe area in the native captures.

Review dark and light appearance, default and larger text, Accessibility
Large, system Reduce Motion, long collection paths, long author names,
missing thumbnails, short and multiline replies. Metadata wraps without
crowding the reading rail. The root or comment affordance is a complete
accessible control. VoiceOver should announce scope, group disclosure,
readable excerpts, selected filters and the next Random action in reading
order. Show state through placement, labels, weight and selection marks
as well as color. Verify dismissal and interactive Back with a preserved
scroll anchor, no content flash, no spurious focus movement or duplicate
sheet. Record simulator labels, actual spoken VoiceOver and physical
haptics as separate observations.

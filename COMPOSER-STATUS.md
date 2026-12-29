# Composer and rich text in build 106

Branch `codex/composer-106` starts at build 105 commit
`42b4001e6e05a4531a2e96f4bfc1ea62365c08c5`.

## Writing and posting

- The inline and expanded composer share one UIKit text view. Resizing keeps
  its first responder, selection, draft, formatting controls, media, and send
  path. The expand control appears after focus and typing. Expanding adds the
  optional collection row, with a sub-collection picker after parent selection.
- The document stores paragraph and list metadata separately from visible
  text and keeps inline styles on the selected range. Return continues a list
  or exits an empty item. The checklist gutters expose tappable buttons and
  the selected item has a text-view accessibility action.
- Drafts, offline outbox payloads, and entries use the existing text column.
  Checklist markers and physical line positions still match the hosted
  synchronization contract. Ordinary bold and italic serialize as existing
  markup where that representation is lossless. Selections such as part of
  a word use invisible inline controls that the older client renders as
  readable, unstyled text. Existing entries remain compatible.
- Feed, entry detail, and comment detail use the same checkbox glyph and
  state. Long formatted bodies put the expand or collapse control above
  their preview so it stays in place during the height change.
- The backend schema, server code, and configuration are outside this pass.

## Verification and release

The signed source passed all 292 Debug and 291 Release tests across 22 suites
in each configuration. The iPhone 17 simulator verified repeated format
toggles, keyboard and caret continuity, draft checkboxes across collapse and
relaunch, and an offline checklist that appeared once after reconnect. The
long-entry disclosure stayed in the same scroll position in both states.
The iPhone SE at Accessibility Large with Reduce Motion enabled verified
that bold and italic selection survived both size changes. Accessibility
labels and checked values were verified in the simulator UI tree. Spoken
VoiceOver feedback remains unverified.

The shared-entry simulator regression also passed for ancestor context,
direct replies, avatar fallback, and restoration of the previous focus.
The loopback share, invitation receipt, and recipient-only claim contract
passed.

Xcode archived and signed Release source
`a6de3f88c9491927e8d2df3513e569c9dc19a255` for `com.sean.kebab`,
version `1.0 (106)`, team `CPAS7LJ7Q5`. The signed IPA SHA-256 is
`3abc6d63dac68272999722fd48b5290955e7ff161f8f8c7c86078ca7b8b1ee02`.
The archive, signed export, simulator captures, and test results are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-106-Evidence.1CaS7M`.

Apple accepted the existing signed archive at 00:56:03 UTC on December 29,
2026. App Store Connect marks the upload **Complete** and shows
[build 1.0 (106)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/66bb1b0a-3229-41d1-a9a7-14e81b422cb4)
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external group received it through
TestFlight Beta App Review with the What to Test notes saved. App Store
Connect screenshots are in the release evidence folder.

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

The full test suites and the simulator captures are recorded with the signed
release artifact.

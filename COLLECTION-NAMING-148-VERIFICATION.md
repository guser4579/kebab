# Build 148 collection naming

## Baseline and implementation

The worktree starts from the verified Build 147 release record
`71a39b3d2e491b04ed526c5d66daac306878b9ab`. The naming editor
was a full-screen overlay with an upper-right save glyph, a deferred
keyboard task, and separate presentation state in the feed and entry
picker. The existing Remind me note step is the visual reference
for field insets, typography, glass, action and keyboard treatment.
Bear and shadcn research supported the compact label and action
hierarchy. Kebab's existing native components supply the visual values.

The feed and full-screen entry picker now present one `CollectionNameSheet`
through `PartialSheetPresenter`. The contextual collection actions hand off
within the same slot. The existing `EntryPartialSheet` and primary action
provide the centered header, gutter, shape, material, grabber, dismissal
and haptic. The editor keeps one measured scroll view while keyboard
space changes. It focuses once after the measured entrance completes.

Creation and rename use the same submit handler for the primary action
and keyboard Done. Renaming preloads the complete name and requires an
actual change. The existing trim, case-insensitive sibling validation
and case-only rename behavior remain. The duplicate message uses the
[standing vertical reveal contract](VERTICAL-MOTION-STANDARD.md).
The feed follows the saved destination, and creation from the entry
picker updates its pending selection. Existing RPCs and rollback own
persistence. The full-screen browsers retain their routes and layout.

## Verification

The production collection RPC definitions were read for comparison.
The simulator used the same create, sub-collection and rename functions
on disposable GoTrue/PostgREST. A local adapter supplied comment totals
to the existing collection-list projection. Production schema and data
were untouched.
[Hosted contract inventory](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Hosted-Collection-Contract.json)

# Build 136 shared activity and larger text

Build 135 signed source `b13edf233378b10151913b437dc45acb7fd06bad`
and release head `275667a50858ec972aa36b0f0e20f0c8a98df75e` establish
the starting behavior. The current Kebab layout, engineering registry, and
Build 134/135 native captures are the reference lock. The Refero typography
and control guidance informed flexible row heights with unchanged default
layout targets. Live Refero was unavailable. Apple’s typography guidance
informed growing type and meaningful glyphs while retaining the same
layout hierarchy. [Apple Dynamic Type guidance](https://developer.apple.com/design/human-interface-guidelines/typography)
· [Build 135 verification](NOTIFICATION-DELIVERY-135-VERIFICATION.md)
· [Build 134 native baseline](BUG-AUDIT-VERIFICATION.md).

## Changes

- The All-feed cursor and the overline now use separate timestamps. Creation
  and manual resurfacing still determine order where applicable. Their
  timestamps carry no shared-activity meaning. Creating an invitation may
  establish an authorization context and retain its internal audit record.
  Copying, creating, replacing and revoking links produce no Activity Center
  receipt or notification. A genuine membership transition, including a
  reusable-link acceptance, moves the canonical root through the same keyset
  order. The existing per-recipient join receipt still excludes the joiner.
  Feed unread counts remain scoped to unread replies.
- Existing legacy direct-share conversations retain their eligible reply
  overlines. The compatibility check returns only a boolean to an active
  viewer authorized for that root. Existing entry and share policies still
  authorize the feed.
- The unread reply dot’s visual hold is 2,700 ms, triple the previous
  900 ms. The same exact-content exposure predicate and 450 ms receipt delay
  control read state. Position, styling, and the feed’s per-user receipt
  projection have their existing behavior.
- The composer’s action rail follows actual growth of a text line. TextKit
  uses the view’s content-size trait. Single-line controls share a center,
  and multiline controls stay anchored to the bottom. Compact and expanded
  editors, headers and action rows retain their default layout footprints
  while giving scaled text more room. Meaningful glyph growth is bounded
  by the existing icon grid. Enlarged bylines can wrap with an aligned
  timestamp. Sheet rows can expand and keep their glyph centered.

## Verification and release

Results will be recorded after the native and hosted runs.

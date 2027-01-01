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

### App suites

| Configuration | Result | Evidence |
| --- | --- | --- |
| Debug | 390 passed across 37 suites | [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Debug.xcresult) |
| Release | 389 passed across 37 suites | [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Release.xcresult) |

Both suites ran from the signed source. The Release test invocation
enabled testability for its test targets. The distribution archive used
the normal Release signing settings.

### Native visual review

The Build 147 baseline confirmed the original full-screen naming flow.
The Remind me note editor supplied a native visual and keyboard-motion
reference. On Build 148, the recording shows the measured naming surface
sliding in at its final height, then rising with the keyboard while the
header, field and full-width button retain their relative positions.
The standard and compact screenshots show one floating surface and a
consistent gutter. The keyboard leaves the primary action readable and
reachable, including at Accessibility Large.
[Pixel samples](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Gutter-Measurement.txt) show
24 pixels on both sides in the 3× iPhone 17 capture, equivalent to 8 points.

- iPhone 17, light · [Build 147 naming](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Before-Naming.png) ·
  [Remind me reference](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Reference-Remind-Me.png) ·
  [Reminder keyboard frames](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Reminder-Keyboard-Frames.png)
- iPhone 17, light · [Build 148 naming and keyboard frames](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Naming-Entrance-and-Keyboard-Frames.png) ·
  [Long prefilled rename](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/After-Naming-Long-Prefill.png) ·
  [Naming within the full-screen entry picker](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/After-Naming-Over-Picker.png) ·
  [Picker interaction recording](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Picker-Recheck/Interaction.mp4)
- iPhone SE, dark, Accessibility Large and system Reduce Motion ·
  [Naming sheet](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/After-Naming-Dark-Accessibility.png) ·
  [Repeated presentation and drag dismissal](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Compact/Interaction.mp4) ·
  [Reduced-motion dismissal frames](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Naming-Compact-Dismissal-Frames.png) ·
  [Compact test manifest](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Compact/evidence.json)

The native tests cover blank and duplicate names, primary-action and
Done submission, full name prefilling, keyboard clearance, touch
targets, and cancellation by tapping outside or dragging. Spoken
VoiceOver, physical haptic feel and physical TestFlight installation
remain unverified.

The standard feed replay created and renamed a long parent name, rejected
a case-insensitive duplicate, then created and renamed a sub-collection.
After a cold launch, the existing selector restored access to the saved
child under its original parent. The test scrolls the tab strip to reach
its destination and uses All as the ordinary starting scope.
[Feed test manifest](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Feed/evidence.json) ·
[Feed recording](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Feed/Interaction.mp4)

The separate picker replay retained the underlying full-screen picker
after outside-tap cancellation, reopened with an empty draft, and returned
to the picker with the created child selected. Together with the compact
Reduce Motion replay, three Build 148 native cases passed. The Build 147
reference capture also passed.
[Picker test manifest](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Native-148-Picker-Recheck/evidence.json) ·
[Build 147 reference manifest](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Baseline-147-Recheck/evidence.json)

## Signed release

Version **1.0 (148)** was archived from
`bc18a689a45c290fa0b36dab544c2e7addb8aa55` on
`codex/collection-naming-148`. The exported distribution app verified as
`com.sean.kebab` for team `CPAS7LJ7Q5` with a valid signature.
Apple accepted the archive upload at **1:02:59 p.m. ET on January 1, 2027**.
App Store Connect shows the exact iOS build as **Testing** in both groups.

[Build 148 in App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/36e3b413-74ff-4b2f-8195-9e1556029808) ·
[kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
[kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/Kebab-1.0-148.xcarchive) ·
[Export identity and checksum](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/signed-build.json) ·
[Upload log](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/upload.log) ·
[Distribution verification](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/testflight-verification.json)

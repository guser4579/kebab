# Search and vertical motion verification

[Implementation audit](SEARCH-MOTION-145-AUDIT.md) · [Standing motion standard](VERTICAL-MOTION-STANDARD.md) · [Release status](MULTIPLAYER-STATUS.md)

## Reference and comparison

The visual reference was the delivered reminder note dismissed in entry
detail on the signed Build 144 runtime. The Replies heading moved from
roughly 389pt to 249pt through successive intermediate positions over
about 200ms. The entry’s body stayed in place. The
timing and native ease-out are now the shared inline role. Its clipped
layout also prevents the reference’s outgoing note from painting over
the following replies.

The Build 144 Activity accordion moved the next section about 250pt in
one sampled step. The candidate disclosed the same child rows with a
height-only clip, and the later rows moved continuously below the fixed
group trigger. The first candidate retained the concealed buttons in
the accessibility tree. The released component mounts the child view
only while its presentation has exposed height and hides it from
accessibility outside the fully expanded state. Activity exact targets,
grouping and authorization retain their existing owners.

The long feed entry kept its top position and the 12pt gap above the
composer in the initial replay. Frame review exposed a crossfade with
incoming body lines briefly over the next entry. Plain and formatted
entries now reveal the full body at its final width through the common
height clip, from the same measured preview to the full height. Feed
scroll compensation, viewport-based Show Less visibility and the
floating controls use their existing owners.

[Reminder reference frames](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Reminder-Reference-Frames.png)
· [Build 144 reminder and Activity recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Baseline-Owned/Interaction.mp4)
· [Activity before frames](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Activity-Before-Frames.png)
· [Feed overlap caught by frame review](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Feed-Anchor-Frames.png)

## Search geometry and interaction

On the same iPhone 17 simulator, the landing shortcut held the same
place and size. The rendered gap from the bottom of its mark to the
history divider grew from **6pt to 22pt**, including the original 6pt
within its 44pt row. The gap between the row boundary and divider is
**16pt**. In the collection browser, the parent and child mark centers
are 48pt apart. The first mark center is 24pt below the header divider
and the last is 24pt above the group divider, within pixel rounding.
The content keeps the original indentation.
[Side-by-side spacing](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Search-Spacing-Review.png)
· [Pixel measurements](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Search-Spacing-Measurements.txt)

Each of the seven chips opens only its category’s options. Parenting
and child names remain legible in scope options. Apply commits only the
open facet and cancellation leaves the current search intact. Native
QA found an early compact candidate reserving the full scroll cap even
for three choices. The limit now belongs inside the measured viewport,
so the shared sheet gets the actual resting height and leaves a usable
outside dismissal area.

A new Search workspace owns its full-archive query and default filters
independently of the feed. After an exact detail push, Back restores
the query, facet values, and result position. Closing Search and
reopening it from another feed collection creates a new session.
Recent-content browsing, Random and canonical authorization use their
existing corpus and routes.

The backend and production configuration require zero changes. The
loopback fixture seeds synthetic grouped replies and a private, due
reminder for the comparison.

## Regression suites and signing

**385 Debug** and **384 Release** tests passed, each across 37 suites,
on signed source `8ad514cd7b0c609c05dc4c5da09782b403cee7ba`.
The exported 1.0 (145) archive passed strict signature validation for
`com.sean.kebab` with production APNs and activity push enabled.
[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Debug-FinalSource.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Release-FinalSource.xcresult)
· [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/Kebab-1.0-145.xcarchive)
· [Identity and IPA hash](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/signed-build.json)

The compact replay showed all seven standalone sheets and the exact
Search result restoration. Independent attachment scenarios exercised
photo swipe, neighboring entry swipe, list restoration and the authorized
personal file after an offline relaunch. The attachment paths were
unchanged in the signed runtime.
[Facet screenshots](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Search-Facet-Review.png)
· [Search session screenshots](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Search-Session-Review.png)
· [Attachment paging recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Attachments-FinalSource/Interaction.mp4)
· [Offline relaunch recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Offline-FinalSource/Interaction.mp4)

## Native evidence

Fourteen distinct native scenarios passed across the candidate and
signed-source rechecks. The grouped Search interaction also had a
failed run when the keyboard covered the disclosure row. The harness
now brings the control above the keyboard before tapping it, and the
case passed on the signed app source.

The release candidate’s Activity Center capture leaves the header and
child text at their final widths throughout the reveal and conceal. The
initial visible height grows and then retraces the same edge.
[Renders from the signed source](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Activity-FinalSource-Map.png)
· [Normal-motion recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Width-Delivery/Interaction.mp4)
· [Per-frame observations](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Activity-FinalSource-Frames.json)

The reminder reference replay kept the same starting and ending reply
positions and exposed intermediate steps with the clip. The full-width
long-entry and checklist replays also kept their text anchor, visible
feed viewport, and 12pt pill spacing before and after explicit collapse.
[Reminder after frames](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Reminder-Delivery-Review.png)
· [Reminder replay](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Normal-Motion-Delivery/Interaction.mp4)
· [Long entry and checklist](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Normal-Feed-Delivery/Interaction.mp4)

| Environment | Verified behavior |
| --- | --- |
| iPhone 17, standard motion | Group disclosure, entry reminder removal, long-entry and checklist anchor. The standard-motion capture explicitly verified the OS setting was off. |
| iPhone 17, Reduce Motion | The same group opens and closes with the immediate layout. The system preference was verified as restored after the run. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Width-Reduced-Delivery/Interaction.mp4) |
| iPhone SE, Accessibility Large, dark | Activity disclosure, the seven facet-specific sheets, independent state, canceled edits, new Search from a child, restored result, Collection spacing, repeated Share, keyboard and drag dismissal. [Search and Share](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Compact-Delivery/Interaction.mp4) · [Grouped Search matches](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Search-Groups-Final/Interaction.mp4) |
| iPhone SE, Accessibility Large, light | Landing and Collection browser geometry and navigation. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Compact-Signed-Recheck/Interaction.mp4) |
| iPhone 17, standard text, light | The complete Search facet and query restoration session. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Standard-Final/Interaction.mp4) |

The viewport and reminder replays use the immediately preceding
`597d624` source. The release’s only app code difference from that
revision reserves the proposed horizontal width in the shared clip at
zero height. Activity Center disclosure, grouped Search matches,
attachment paging, and offline relaunch passed again on the signed
source.

## Verification boundaries

The native evidence uses synthetic content on simulated iPhone 17 and
iPhone SE hardware profiles. Spoken VoiceOver, physical haptic quality
and physical installation of this build require a device check.
The user separately confirmed that baseline Build 144 works on
physical hardware. The documented release comparison uses the existing
approved Vault record and current repository standards.

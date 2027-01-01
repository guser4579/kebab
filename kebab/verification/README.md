# Kebab verification and release

Run from the repository root. Select project-owned simulators, a disposable
loopback Supabase/Mailpit stack and an evidence directory outside the worktree.
Record the repository commit at build time and the exact simulator app path.
Avoid booting extra simulators when the host is close to its process limit.

## App suites

```sh
xcodebuild -project kebab/kebab.xcodeproj -scheme kebab -configuration Debug \
  -destination "platform=iOS Simulator,id=$KEBAB_SIMULATOR" \
  -parallel-testing-enabled NO -jobs 2 -resultBundlePath "$KEBAB_EVIDENCE/Debug.xcresult" test

xcodebuild -project kebab/kebab.xcodeproj -scheme kebab -configuration Release \
  -destination "platform=iOS Simulator,id=$KEBAB_SIMULATOR" ENABLE_TESTABILITY=YES \
  -parallel-testing-enabled NO -jobs 2 -resultBundlePath "$KEBAB_EVIDENCE/Release.xcresult" test
```

Give retries new artifact paths. Preserve initial failures, isolate their
cause and report the final complete suite counts. An existing source outside
the authorized task can stay tracked for the bug audit. Test counts can differ
when Debug-only cases are correctly absent from Release.

## Native evidence

Build the main scheme for Debug simulator. Build the separate verification
scheme with `xcodebuild build-for-testing -project
kebab/verification/KebabNativeUITests.xcodeproj -scheme KebabNativeUITests
-destination "platform=iOS Simulator,id=$KEBAB_SIMULATOR"`. Use that build's
`.xctestrun` and the main scheme's Debug `.app`.

Fixtures are defined by the tests and use their existing ports and seeded
identity conventions. Start a fresh fixture when its prior mutations would
change the scenario. Other tests may deliberately reuse a fixture. Reset an
app or simulator keychain only on a task-owned simulator. An expired or
aged-out Mailpit identity needs a fresh seed. A signed avatar assertion
requires a cold avatar cache. Keep real account credentials and production
data out of simulator output.

| Coverage | Native case and fixture |
| --- | --- |
| Exact Activity targeting, read, feed order and swipe | Run `testSharedActivity131ChronologyAndExactRead` first to create replies, then run `testSharedActivity131ActivitySwipeRestoresExactRow` in a separate invocation on the same fixture and simulator. Start `shared_feed_activity_130_simulator.mjs --follow-up` (55583). XCTest may schedule selected tests by name. |
| Genuine new-root count while off the live edge | Run `testNewEntryCounter134ExcludesSharedMovesAndDeletedArrivals` with a fresh `shared_feed_activity_130_simulator.mjs --new-entry-counter` fixture (55585). It verifies an existing shared move, a genuine remote arrival, a removed arrival and the restored live edge. |
| Offline reply recovery and Send to AI | `testSharedActivity131OwnOfflineReplyPromotesOnceAfterRelaunch`, `testSharedActivity131MarkdownShareAndOffline`. Same follow-up fixture. |
| Dark Accessibility Large Activity | `testActivityPreviews132DarkAccessibility`. Set the simulator's content size to Accessibility Large and use `shared_feed_activity_130_simulator.mjs --reply-previews` (55584). Call `/__test/first` and then `/__test/second` on port 55584 to seed the preview pair before the test. |
| Keyboard, contextual sheet, Reduce Motion and composer | `testClient115UnifiedContextualSheets` and `testClient123CompactComposerReduceMotion`. Start `multiplayer_invitation_simulator.mjs --extended-activity` (55566). |
| Dark collection and subcollection navigation | `testCollection126NavigationDarkReduceMotion`. Start `multiplayer_invitation_simulator.mjs --collection-navigation` (55567). |
| Explicit resurface and rapid history | `testClient102ChecklistResurfaceAndPagination`. Start `multiplayer_client_101_local.mjs --serve <synthetic-avatar.jpg>` with `KEBAB_VISUAL_PROXY_PORT=55554`, then run the same fixture with `--seed-visual --client-102`. |
| Reactions and reminder presentation | `testReactions127AccessibilityLarge`. Set Accessibility Large and start `multiplayer_invitation_simulator.mjs --reactions-127` (55568). |
| Native app icon badge | Use a fresh iPhone simulator with `shared_feed_activity_130_simulator.mjs --reply-previews` (55584). Run `testAppIconBadge137KeepsUnreadUntilExactActivityIsViewed` to grant notification permission and capture the Home Screen count through exact reads and offline relaunch. Run `testAppIconBadge137HonorsSystemBadgesSetting` on the same simulator and fixture to verify a system badge opt-out. Run the [physical delivery scenarios](../../APP-ICON-BADGE-137-VERIFICATION.md#physical-iphone-follow-up) separately. |
| Startup latency and authorization | Start `shared_feed_activity_130_simulator.mjs --latency-138` (55587). Run `testLatency138CachedColdLaunchAndOfflineReturn` on the same simulator and fixture for both build comparisons, without builds or other simulator tests running. Use a fresh account for `testLatency138CachelessFeedAndRevocationDuringHydration`. Capture the app's `com.sean.kebab` / `Latency` log separately from the XCTest wall clock. |

Fixture scripts are under [supabase/tests](../../supabase/tests).
For the existing native app overrides, the underlying local API/Mailpit are
at ports 55540/55543. Set `KEBAB_LOCAL_GATEWAY_PORT=55540` for matching
scripts. The runner installs the provided app without removing its data.

```sh
python3 kebab/verification/run_native_scenario.py \
  --simulator "$KEBAB_SIMULATOR" --app "$KEBAB_DEBUG_APP" \
  --app-source "$KEBAB_APP_SOURCE" --xctestrun "$KEBAB_XCTESTRUN" \
  --out "$KEBAB_EVIDENCE/Light-Activity" \
  --test testSharedActivity131ActivitySwipeRestoresExactRow \
  --expect-screenshot autonomy-back-light-detail
```

The runner keeps `Tests.xcresult`, the movie, raw logs, exported attachments
and an `evidence.json` report. Each requested test must pass exactly once.
Each required PNG must resolve once for the specified simulator. The reported
app source is the commit provided from the build record. The harness commit,
dirty flag, device and build number are recorded independently. Inspect
rendering, keyboard transitions, dot/scroll behavior and other interaction
details yourself. The manifest establishes evidence presence and test
results. XCTest accessibility labels, values and actions do not establish
spoken VoiceOver traversal or physical haptic feel.

## First Experience native replay · 143

Use the same app and harness runner above. Start the existing loopback Supabase, SMTP sink and gateway. On a disposable fixture run `node supabase/tests/multiplayer_invitation_simulator.mjs --extended-activity --client-118 --first-experience` with the loopback environment. Use its 55566 listener only. The optional routes intercept synthetic profile failures and count invitation operations. The collection adapter supplies two missing local operations for a synthetic owner. These routes are test fixtures. Never enable them against a deployed service.

Use a new output directory per invocation, reset only the designated test application and its disposable simulator keychain between independent journeys, and keep the same session within a relaunch test. Avoid simultaneous paste tests. Check Mailpit fixture recency and OTP cooldown before a repeat. Record initial failures. Use the matching existing device and fixture flags for 108, 114, 121, 126, 127, 131 and 141 as documented here and in NativeProbeTests.

| Native test suffix after testFirstExperience | Expected evidence | Important boundary |
|---|---|---|
| Capture | fe-new-all, fe-first-row, fe-email | Immediate focus, real typed content and restored entry. Baseline 141 has no profile sheet. |
| EmptyAgain | fe-returning-empty | Delete only the test entry, then relaunch. |
| CollectionDraft | fe-child-found | Destination and text across closure, one insertion, then retrieval. |
| ExitAndEmpty | fe-zero-random, fe-restored-draft | No fake activity or results. Cancel sign-out, then relaunch. |
| SaveEmail | fe-saved-name-email | Same recipient field, no delivery. |
| CopyRetry | fe-name-retry, fe-copy-confirm, fe-link-created | Reject a save, preserve input, inspect pasteboard sentinel and operation counts before confirming. |
| PhotoCancel | fe-picker-cancel, fe-picker-resumed | Native picker return preserves the name. Skip resumes email without a request. |
| SkipLinkAndCancel | ref-relaunch-offer | Skip is local to an attempt. A fresh invitation after relaunch offers again. |
| LookupFailureAndDismissal | ref-dismiss-reoffer | Unknown bypass, slow dismissal, fresh eligible read and re-offer. |

Use the same isolated gateway for the profile scenarios. Avatar objects are temporary authenticated, per-owner simulator fixtures in memory. They accept only the explicitly enabled synthetic accounts. Do not overlap tests that change this gateway’s error mode or assert its operation counters.

| Native test suffix after testRefinement | Key check |
|---|---|
| Deck | Record at least three cycles. Check constant CTA and decorative controls absent. |
| ReducedMotionAndLegal | Stable deck and field, both policies and restoration of the original system setting. |
| Menu | Ambient root, solid Appearance, Manage account, Edit profile and Feedback, return and dismissal. |
| TypingReflow | At XXXL, type and delete repeated multiline content. Restore the draft and send it. Inspect crash logs as well as screenshots. |
| PhotoOnlyAndRemoval | Save photo only, preserve it when adding a name, bypass complete profile, check direct pasteboard change, remove the photo and re-offer with prefilled name. |
| CombinedSaveRetry | Reject the write after upload. Verify cleanup, retained image and text, retry, no delivery and complete-profile bypass. |
| EmptyQuery and SearchHistory | Verify empty idle Search, actual empty-archive query, clearing and a real recent search. |

Run AccountSwitch on a fresh test installation. A prior Random draft must evoke the local-work warning. Exercise that guard separately with ExitAndEmpty. Preserve the original failure evidence. Use the [current release record](../../FIRST-EXPERIENCE-REFINEMENT-VERIFICATION.md) for the precise fixture and hardware limitations.

Also exercise testClient114RetainsInvitationThroughSignup with fe-arrived-after-signup. Inspect the interval between preview dismissal and exact detail in the recording. Use the current shared header and actual target text. Exercise testSharedActivity131OwnOfflineReplyPromotesOnceAfterRelaunch using the follow-up receipt fixture. For testClient108CameraUsesTheCompactAttachmentRoute request 108-native-camera or 108-camera-unavailable according to the actual simulator capability. For retrieval accessibility use 141-accessibility-exact-result. Review the permission UI, clipboard, retry and scroll behavior manually in addition to assertions. Keep the local sink and any operational exports private. Check fixture ownership before cleanup and verify counts afterward.

## Service checks

Run the relevant checked-in loopback contracts, for example
`shared_feed_activity_130_test.mjs`, `reactions_activity_127_test.mjs` and
`reminder_activity_128_test.mjs`, with the local gateway configuration.
Cover retries and isolation for the author, active member, outsider and
revoked viewer. Keep results aligned with what the environment actually
supports.

Where authorized, the existing hosted harness verifies Realtime delivery
and protected reads using tagged synthetic accounts. Use the narrow matching
contract, keep its cleanup output and report both authorized and outsider
observations. Harness execution and schema deployment are separate decisions.

## Inline vertical motion acceptance

Read the [standing motion contract](../../VERTICAL-MOTION-STANDARD.md).
For each new or changed vertical transition, inspect a native recording
alongside the delivered reminder note dismissal. Exercise reveal,
conceal, quick reversal, Reduce Motion, stable scroll and width,
and hidden-control accessibility at relevant device sizes and text
sizes. Confirm the simulator’s actual Reduce Motion state before a
standard-motion capture and verify restoration after a reduced-motion
scenario. Preserve the time series or comparison frames and full
recordings in the release evidence.

## Reminder feed and Search reliability

Use `retrieval_141_simulator.mjs --attachment-browse --search-motion
--reliability-146` for the native reminder, deletion, Copy Link, Search,
and collection-picker scenarios. Use a fresh simulator session for each
fixture family or explicitly sign out before switching accounts.
Allow contextual actions to enter the visible viewport before tapping.
Keep the activity latencies from the app's `Latency` category separate
from elapsed XCTest queries. Exercise preview delay and verify that the
initial receipt layout is already available.

Run `reminder_feed_and_private_root_146.mjs` against disposable GoTrue
and PostgREST after applying the versioned migration. It checks the
server cursor, account isolation, cleared schedules, an authorization
failure, idempotent removal, root redaction and a surviving reply.
The hosted release harness has the matching `--reliability-146` mode.

## Release and handoff

For the Build 147 refinement, seed the local retrieval simulator with
`--search-motion --reliability-146 --device-refinement-147`. Compare
short and multiline standalone receipts with an expanded parent and
indented children. Record the actual top and bottom gaps and the dot
and avatar centers from the rendered screen. Run the legacy reminder
relaunch test and confirm that the same occurrence stays dismissed after
reconnect, that “Reminded” remains, and that a replacement occurrence
can arrive independently.

Use `device_refinement_147.mjs` for the separate-account link and reminder
contract. Hosted validation verifies actual recipient reads through the
entry projection and requests fresh private Storage authorization.

1. Check approved scope, clean source, current version/build and any existing
   Apple build before allocating a number. Documentation and test-harness
   work carries forward the signed runtime source. Record the source diff.
2. For a runtime release, archive the authorized Release source with the
   existing Apple Distribution team and app identifier. Export using the
   approved distribution settings. Validate bundle/version, entitlements,
   embedded signing, absence of debug launch configuration, and IPA hash.
   Save source SHA, artifact paths and validation results outside the repo.
3. Upload the authorized exact build using the established TestFlight
   workflow. Wait for processing, verify against App Store Connect and add
   or confirm the build in each requested group. Capture independent build
   records or screenshots for `kebab-beta` and `kebab-beta-ext`. Sign-off
   from a device and an Apple upload receipt have separate meanings.
4. Update the governing record and release status with finished test counts,
   rendered evidence, signed source, archive and individual group status.
   Include skipped or blocked checks, actual physical-device evidence and
   any decisions for Sean. Verify upstream matches the clean branch.

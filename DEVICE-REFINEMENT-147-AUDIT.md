# Build 147 physical-device follow-up

Build 146 was signed from `0cbd1a9a54cde359c4c6f9c3ebd07cbb27484e27`.
The release record and harness are based at `c074add092bd2e5541c268a1aaff48417f6ebf1f`.
Sean's physical-device report supplies the regression scenarios.

The [engineering registry](KEBAB-ENGINEERING-GUIDE.md), [decision ledger](MULTIPLAYER-DECISION-LEDGER.md),
[vertical motion standard](VERTICAL-MOTION-STANDARD.md), and [146 evidence](RELIABILITY-146-VERIFICATION.md)
govern the affected UI and persistence paths. The shipped accordion parent
is the visual reference for spacing. The existing Kebab sheet and delivered
reminder note are the presentation and motion references. Bear and shadcn
Refero research reinforced compact copy and using the row itself as the
visual structure. Kebab's native rows, material, typography and dividers
govern all actual values.

| Report | Baseline finding | Correction |
| --- | --- | --- |
| Standalone Activity alignment | Both forms have the same vertical outer inset. Standalone exact previews reserve two lines even when there is only one visible line. The avatar and unread dot center on the invisible line as part of the text stack. | Share the parent's natural-height text layout for standalone rows. Retain the existing layout for accordion children and keep preview enrichment asynchronous. |
| Copy Link on a web preview | Plain text and body URLs succeed. A saved `type: link` with a public destination fails with K1181 and has no legacy image copy to prepare. The normalization step assumes all structured links are private Kebab entry references. | Preserve validated web previews separately from transferable files and project them through the existing authorized entry view. Existing private references use the reference table. Preserve media and reply validation. Use the existing contextual sheet with the title and Done for terminal sharing failures. |
| Legacy reminder dismissal | The baseline Swift encoder truncates occurrence timestamps to three fractional digits. It also rounds some three-digit values down on its own parse/format round trip. The exact equality update can match no schedule while returning success. Once the pending write is cleared, a server refresh restores both unread and note state. | Send the full occurrence key, persist exact acknowledgement intents across reconnects, and make server acknowledgement monotonic and private. Opening ends unread; dismissing also records note dismissal. Match eligible historical receipts without treating them as the current schedule. |
| Overline | The existing native and accessibility strings read “Reminder due”. | “Reminded” describes the retained chronology. The existing seven-day date remains independent of dismissal. |

The service reproduction is recorded in
[Baseline-Services.log](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Baseline-Services.log).
Check the native row and dismissal recordings against the exact Build 146
source. The hosted change should install only additive code and private
metadata storage without rewriting existing entries or storage buckets.

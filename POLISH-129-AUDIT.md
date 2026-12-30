# Build 129 Activity and collection polish

The baseline is the clean Build 128 release branch at
`c14b65f2a0b8598d6da26922c02447189520b0c6`, including signed source
`9a0392ffffe4e7ae89700b5001f32b025a4c5b4f`.

## Design and implementation decisions

The current Kebab components and native Build 128 captures are the primary
reference. The pass retains the typography, surfaces, action glyph, and
notification navigation. The Habit and Humane Product Design Brief,
Multiplayer Technical Brief and Decision Ledger, Notification Center
Discovery, Build 127 reaction audit, Build 128 Activity audit, and release
status establish the prior behavior. The live Refero connector is unavailable.
The bundled Refero craft guidance supports a visible interaction surface
and an independently sized touch target.

| Area | Decision | Basis |
| --- | --- | --- |
| Reaction chips | Use one balanced group inset and one 6-point visual pill inset, independent of the 44-point interaction target. | Build 128 uses Kebab's shared wrapping layout and the user requires more space inside the capsule. |
| Activity loading | Keep Build 128's stable scroll container and bounded requests. Pull-to-refresh recovers from failure. Existing rows stay visible during revalidation. | Build 128's native reproduction showed a valid page can be lost by an unstable empty scroll viewport. |
| Notification rows | Center the reminder clock next to the complete content column. Tap opens the original target and acknowledges it. Hide receipt-history and overflow affordances. | The product brief for this build keeps existing grouping, read semantics, and receipt storage. |
| Collection membership | Merge the current collection projection into direct entry reads before publishing an edit or shared update. | Direct reads have content and revision fields. Feed and search projections separately resolve collection IDs, labels, and parent relationships. |

The technical scope is the iOS app and its verification fixtures. Existing
hosted receipt, reaction, privacy, and collection contracts continue to apply.

# Shared entries and chronological activity

## Build 129 reproduction and scope

Base: signed source `c5ccab188c0e29368c0245a5be0f8c4528493dce`; clean release head `a852ae6b92042e3b6a3adbb92e569eea1300c056`. Against the local Supabase stack, two independently authenticated accounts verified that a shared root between two personal roots stayed in its original position after two collaborator replies. Activity Center returned both receipts while the feed RPC collapsed them to one cue. An explicit resurface moved the original root. The current detail uses the ordinary sticky bar, with identities in the thread. Collaboration membership and avatars already have server authorization, but detail has no roster projection.

Reviewed the available Habit and Humane Product Design Brief, Multiplayer Technical Brief, Decision Ledger, Notification Center and Shared Entry Discovery, Engineering Handoff, Build 129 audit and status, and Kebab's repository visual guidance. The standalone Product Vault Index, Design and Interaction Standards, and Visual Polish Backlog were not located in the local sources. The Refero connector was unavailable. The bundled Refero motion guidance on preserving context during layout changes and Build 129's rendered Kebab components guide this pass.

| Seam | Proposed contract |
| --- | --- |
| All feed and keyset cursor | Read the maximum of root creation, the existing resurface clocks and the latest immutable shared-reply event. Break ties by descending root UUID. Keep old RPC contracts available. |
| Refresh and scrolling | Merge by canonical entry ID and keep the newest known server cursor value for each row. Hold movement away from the stable live edge and while scrolling, using the existing unseen-arrival behavior. An outbox reply can promote its root provisionally while awaiting the server clock. |
| Read state | Project each eligible unread reply receipt. Use the existing durable read mutation from both routes and acknowledge feed replies only after visible exposure. Reading does not modify the chronological key. |
| Detail presentation | Extend the sticky detail bar with a leading collaboration group, centered status pill and optional participant stack. Reuse profile avatars and the contextual sheet, with a server-authorized roster and no on-device roster snapshot. |

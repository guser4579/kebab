# Kebab bug audit decisions

The current audit brief settles the counter, minimum effective touch region,
authorization on known deletion or revocation, and existing export scope.
The following boundaries do not block the confirmed fixes.

| Decision | Observed problem and interpretations | Recommendation and reason | Owner and specific approval |
| --- | --- | --- | --- |
| D01 · Shared content before a fresh access check | A network outage can prevent a fresh permission verdict while a previously authorized thread is still in memory. A confirmed denial must evict immediately. During an unknown-access interval, plausible policies are showing the last authorized view with an explicit offline state or withholding it until revalidation. | Keep the established in-memory offline flow in this corrective release. A defined offline access lease or explicit authorized-snapshot policy would clarify the experience while preserving offline draft recovery. | [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md), [engineering contracts](KEBAB-ENGINEERING-GUIDE.md) and Product Vault Technical Brief. Sean should decide whether previously authorized shared reading is available during disconnected foreground sessions, and for what interval and presentation. |
| D02 · Search and retrieval extensions | A broader Search experience could surface authorized shared history, more explicit collection refinements or new retrieval ordering. Those choices would change scope or ranking and have offline storage implications. | Prioritize Search and retrieval discovery as the next feature track. Preserve the current permission scope and prove access/retention behavior before considering broader indexing. | [Engineering contracts](KEBAB-ENGINEERING-GUIDE.md) and Habit Brief. Sean should approve the next retrieval job and the scope of any shared or offline index. |
| D03 · New feedback behavior | Existing unread indicators and accessibility metadata communicate the approved activity and read-state behavior. An additional banner, announcement, push channel or haptic for existing-root movement would change product behavior. | Reuse current read-state and notification semantics. The arrow returns to the live edge without labeling an existing root as new. | [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md) and Habit Brief. Existing rules need no approval. If new feedback is proposed, approve its trigger, audience and form separately. |

Markdown import remains deferred. The audit did not choose a new retention
policy, persistent shared search, cross-device feedback or notification channel.

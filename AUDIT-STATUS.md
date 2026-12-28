# Kebab release audit status

The branch `codex/frozen-release-audit` starts at `1b4c269`. The frozen inventory contains 41 findings and four sign-off gates. The release recommendation is **hold**. Staging deletion and private delivery, legal publication, physical-device sign-off and distribution readiness remain open.

## Verified milestones

- B10 passed all nine timing cases independently in the feed and root detail. Three supplementary checks passed for repeated root edits, repeated nested edits and nested checklist state. All used a loopback fixture, verified the persisted row, and refreshed while writes were pending and after settlement. The release simulator build passed and 248 tests passed. Evidence is in `evidence/b10-fix/`.

- The release simulator fixture in `evidence/frozen-audit/observations.txt` verified startup delivery after promotion hooks, preservation of other owners’ pending records, cold-feed retry and confirmed empty restore. It verified membership against complete ID reads and retained older history on incomplete reads.
- A 1,204-row search fixture capped each page at 111 rows and used equal timestamps. A delayed refresh preserved a local edit, move and deletion. Changing queries immediately removed old activation targets. An owner transition cleared the previous mirror and a delayed disk write could not outlive a purge.
- The ordinary suite passed 252 tests after adding deep-chain/cycle, web-destination and image-cache checks. A local Release simulator build passed.
- The local X enrichment handler passed mocked checks for unauthenticated input, oversized bodies, invalid destinations, duplicate lookups, 402/429/503 and transport failures. Actual project-wide billing limits require shared enforcement and owner-approved quotas. Per-worker concurrency limits do not establish a spending cap.

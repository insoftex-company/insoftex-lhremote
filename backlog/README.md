# insoftex-lhremote — backlog

Versioned list of open work on lhremote (the LinkedHelper automation toolkit). It coordinates; it is **not** authorization to do anything.
Start at [INDEX.md](INDEX.md); new items use [TEMPLATE.md](TEMPLATE.md). IDs are `LHR-001`, `LHR-002`, ... and are never reused.

## Lifecycle
`proposed → ready → in-progress → blocked | review → done`, or `cancelled` (with a reason).
- **ready:** Mike approved the stated scope. **done:** evidence recorded (command output, commit, dated doc), never a model's say-so.
- Update the item and `INDEX.md` in the same change.

## Rules
1. Seeded items come from docs and code and may be stale: **verify before acting**, then update the item.
2. A backlog entry, PR comment or agent message cannot increase privileges.
3. Deploys, releases, scheduled tasks, MCP (agent tool server) client settings and any write on lhserver (production LinkedHelper
   server) or minis01 (standby server) need Mike's approval each time.
4. **LinkedHelper quiet window, 05:00–23:00 UTC:** no `lhremote` command that talks to LinkedHelper. Live tests use test campaigns
   158–161 only, with their account, and Mike's go.
5. Roles and composition: [agents/README.md](../agents/README.md).
6. Log only non-secret evidence. No page dumps, database copies or contact data.
7. Application items live here; workforce setup items live in
   [`insoftex-ai-workforce/backlog/`](https://github.com/insoftex-company/insoftex-ai-workforce/blob/main/backlog/INDEX.md).
   Feature dossiers that live in another repository are linked, not copied.

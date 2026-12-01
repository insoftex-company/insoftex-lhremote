# insoftex-lhremote — backlog index

Seeded 2026-11-30 from docs and code; live state was not checked. Names: lhremote = this LinkedHelper automation toolkit;
lhserver = production LinkedHelper Windows server; minis01 = standby Windows server; E2E = end-to-end tests on a real LinkedHelper;
MCP = the agent tool server; ADR = architecture decision record. A backlog item is not permission to do it.

| ID | Priority | Status | Owner | Objective | Depends on |
| --- | --- | --- | --- | --- | --- |
| [LHR-001](LHR-001.md) | P1 | proposed | devops + Mike | Decide and document the real release and deploy path | none |
| [LHR-002](LHR-002.md) | P1 | proposed | devops | Deploy 0.28.7 to lhserver | LHR-004 |
| [LHR-003](LHR-003.md) | P1 | proposed | tester + devops + Mike | Define how E2E tests are run on lhserver | none |
| [LHR-004](LHR-004.md) | P1 | proposed | devops | lhserver: fix `git fetch` hanging over SSH | none |
| [LHR-005](LHR-005.md) | P2 | proposed | tester | Verify `campaign-pause` against a person in a Waiter | LHR-002, LHR-003 |
| [LHR-006](LHR-006.md) | P2 | proposed | tester | Verify a moved-on person runs after resuming a self-paused campaign | LHR-002, LHR-003 |
| [LHR-007](LHR-007.md) | P3 | proposed | tester | Verify a Stand by campaign runs people added later | LHR-002, LHR-003 |
| [LHR-008](LHR-008.md) | P2 | proposed | tester | Verify `campaign-ignore-reply` and its Replied list number | LHR-002, LHR-003 |
| [LHR-009](LHR-009.md) | P2 | proposed | tester | Verify the `campaign-put-back` call | LHR-002, LHR-003 |
| [LHR-010](LHR-010.md) | P2 | proposed | devops | Check MCP client entries on both Windows hosts and fix the stale doc line | none |
| [LHR-011](LHR-011.md) | P3 | proposed | devops | lhserver: remove the pnpm global shim for `lhremote` | LHR-010 |
| [LHR-012](LHR-012.md) | P3 | proposed | devops | minis01: remove the `%LOCALAPPDATA%\lhremote` leftover | none |
| [LHR-013](LHR-013.md) | P3 | proposed | `insoftex-espocrm-extension` owner + Mike | lhserver: retire `~\p6-lhdb-copies` when the P6 tests end | LHR-005, 006, 007 |
| [LHR-014](LHR-014.md) | P2 | proposed | tester | Run the remaining Windows acceptance checks with LinkedHelper | LHR-003 |
| [LHR-015](LHR-015.md) | P3 | proposed | code-reviewer | Do the requested review of the Windows listener and account-start fixes | none |
| [LHR-016](LHR-016.md) | P3 | proposed | implementer | Update the stale ROADMAP | LHR-001 |
| [LHR-017](LHR-017.md) | P3 | proposed | implementer | Document which issue tracker the `#8xx`–`#9xx` numbers refer to | none |
| [LHR-018](LHR-018.md) | P3 | proposed | implementer | Re-verify repo memory entries and make the freshness check blocking | none |
| [LHR-019](LHR-019.md) | P3 | proposed | implementer | Record the 2026-11-25 campaign commands in the CHANGELOG | none |
| [LHR-020](LHR-020.md) | P2 | proposed | implementer | Close the open known gaps in the runtime doc | none |
| [LHR-021](LHR-021.md) | P2 | proposed | implementer | Fix counter parsing for other languages and abbreviated counts | none |
| [LHR-022](LHR-022.md) | P3 | proposed | implementer | Work through the remaining ADR-011 follow-ups | none |
| [LHR-023](LHR-023.md) | P3 | proposed | Mike | Decide whether Codex sandbox users may keep reading `~\.secrets` | none |
| [LHR-024](LHR-024.md) | P1 | review | Coordinator (lhremote) | Bring the repo into AI-workforce compliance (plan and record) | none |
| [LHR-025](LHR-025.md) | P1 | proposed | implementer | Fix `campaign-add-action` so it cannot break a campaign | none |

Policy: [README.md](README.md) · Template: [TEMPLATE.md](TEMPLATE.md)

## Owned elsewhere (not seeded)
From [Windows host layout](../docs/windows-host-layout.md) § Not yet compliant:
- The daily CRM synchronisation script logs under `%LOCALAPPDATA%`: `insoftex-espocrm-extension` (CRM repository).
- No installer for the files of `insoftex-admin-tools` (admin scripts) and `insoftex-espocrm-extension`: those two repositories.

Elsewhere:
- minis01 `git fetch` hang: [ADM-014](https://github.com/insoftex-company/insoftex-admin-tools/blob/main/backlog/ADM-014.md) in `insoftex-admin-tools`.
- Daily-script campaign runs (feature dossier): `insoftex-espocrm-extension`, [CAMPAIGN_RUNS_LHREMOTE_OPS.md](https://github.com/insoftex-company/insoftex-espocrm-extension/blob/3f25d90029aebc70ec47783c2f3af1f1f38fa996/docs/features/CAMPAIGN_RUNS_LHREMOTE_OPS.md).

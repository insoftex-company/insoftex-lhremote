# Agent roles for insoftex-lhremote (automation toolkit for LinkedHelper, a LinkedIn automation app)

Project role files. Each one specializes or restricts the shared contract of the same name in
[`insoftex-ai-workforce/agents/roles/`](https://github.com/insoftex-company/insoftex-ai-workforce/tree/62f4eb4269c2ad09cac207d22eba68467f5705d9/agents/roles)
(the workforce repository), pinned at commit `62f4eb4269c2ad09cac207d22eba68467f5705d9`. They never broaden it. They are declarative: real permissions come from the
runtime (Claude Code or Codex settings, OS user, API keys, Orca — the multi-agent IDE).

| Role | File | Typical runtime and host |
| --- | --- | --- |
| Implementer (makes one approved change) | [roles/implementer.md](roles/implementer.md) | Claude Code, MacBook or minis01 |
| Code reviewer (independent review of a diff) | [roles/code-reviewer.md](roles/code-reviewer.md) | Codex, MacBook, read-only checkout |
| Tester (end-to-end tests on real LinkedHelper) | [roles/tester.md](roles/tester.md) | Claude Code, lhserver |
| DevOps (release and Windows deploy) | [roles/devops.md](roles/devops.md) | Claude Code, MacBook for the release commit; lhserver and minis01 for deploys, with Mike |

## How a worker spec is composed

The coordinator passes all of these explicitly. **Orca does not discover them.**

1. The shared role contract at the pinned SHA (commit id).
2. This repo's role file.
3. `AGENTS.md` (entry point for Codex and OpenCode) and `CLAUDE.md` (canonical instructions).
4. The named docs the task needs (`docs/...`) or a [backlog](../backlog/INDEX.md) item.
5. The task contract: scope, acceptance criteria, host, **base branch** (normally `origin/main`, the main branch on GitHub) and commit, whether to push, approvals.

Independent reviews run on Codex, so the reviewer is not the model family that wrote the change.

## Hosts

Facts as of 2026-11-30, from the workforce host profiles ([lhserver](https://github.com/insoftex-company/insoftex-ai-workforce/blob/62f4eb4269c2ad09cac207d22eba68467f5705d9/agents/hosts/lhserver.md),
[minis01](https://github.com/insoftex-company/insoftex-ai-workforce/blob/62f4eb4269c2ad09cac207d22eba68467f5705d9/agents/hosts/minis01.md), verified 2026-11-29/30) and [Windows host layout](../docs/windows-host-layout.md). Live state was not re-checked.

| Host | What it is | Use here | Limits |
| --- | --- | --- | --- |
| MacBook | Mike's laptop (macOS) | development, tests, release commits, reviews (`codex`, the OpenAI coding agent, is not on lhserver) | project roles run E2E (end-to-end tests) on lhserver, not here |
| lhserver | Windows 11 server running **production** LinkedHelper; lhremote "Source" host (produces backups) | E2E tests and deploys, with Mike's approval | Orca workers run in session 0 (background services), so they cannot drive LinkedHelper; `git fetch` hangs ([LHR-004](../backlog/LHR-004.md)); `codex` and `gh` (GitHub CLI) not on PATH |
| minis01 | second Windows server; lhremote "Standby" host (receives backups, can take over) | development; deploys with Mike | Orca runs in the console session; `git fetch` hangs ([ADM-014](https://github.com/insoftex-company/insoftex-admin-tools/blob/main/backlog/ADM-014.md), tracked in admin-tools) |

## Rules for every role
- The sync rules in `CLAUDE.md` (fetch, fast-forward, never discard parallel work) apply on every machine.
- No force push, no `git reset --hard`, no branch deletion to get past a sync problem.
- **LinkedHelper quiet window, 05:00–23:00 UTC every day:** no `lhremote` command that talks to LinkedHelper
  (`--version` and `--help` are fine). Mike can lift it ([workforce note](https://github.com/insoftex-company/insoftex-ai-workforce/blob/62f4eb4269c2ad09cac207d22eba68467f5705d9/agents/templates/orchestrator-permissions.md), section "Auto-approve hook").
- Live tests use **test campaigns 158–161 only, with their account** (329925; campaign ids repeat across sender accounts), and Mike's go.
- Diagnostics bundles (page dumps and screenshots written on failures) and LinkedHelper database copies hold personal data: never upload or commit them.
- Never put secrets in files, docs, memory or logs.

## Worktrees (Mike, 2026-12-03)
Use this project's existing Orca worktrees first (normally the main checkout on `main`). A new worktree is allowed only with a
reason written in the plan or worker spec: the existing ones cannot do the task, are on other branches, or another agent is using them.

## Who handles what (Mike's project map, 2026-12-03)
When a task touches another area, ask that project's Coordinator or Curator (or the Orca Coordinator bot) instead of working in its repo.

| Area | Project | Covers |
| --- | --- | --- |
| Knowledge and configuration | `insoftex-ai-workforce` | corporate knowledge base for AI automation, agent roles and apps; Orca configuration and integration; kept by the Knowledge Curator bot |
| | Knowledge Base (Obsidian, `~/Documents/KnowledgeBase`) | Mike's personal research and ideas |
| Marketing group (Curator agents on Codex; content and data, not code) | `insoftex-marketing` (`~/Documents/WORKSPACES/insoftex-marketing`) | content: Notion campaign descriptions, LinkedIn messages, emails, collaterals |
| | `insoftex-espocrm` (`~/Documents/WORKSPACES/insoftex-espocrm`) | EspoCRM data: analysis, insights, updates |
| | `insoftex-linkedhelper` (`~/Documents/WORKSPACES/insoftex-linkedhelper`) | LinkedHelper campaigns (lhserver, later perhaps minis01); LinkedHelper ↔ EspoCRM data sync |
| Coding, configuration, deployment (Coordinator chats) | `insoftex-espocrm-extension` | custom EspoCRM extensions |
| | `insoftex-crm-chrome-extention` | Chrome extension extending the CRM |
| | **`insoftex-lhremote` (this repo)** | the `lhremote` tool for agents working with LinkedHelper (data extraction, sync), LinkedHelper ↔ EspoCRM sync scripts |
| | `insoftex-kimai` | Kimai extension for time.insoftex.com |
| | `insoftex-admin-tools` | AI skills and plugins (incl. the Company Classification Framework); the single store for skills |
| | `insoftex-docker` | VPS and server configuration (backup and Docker scripts) |
| | `insoftex-n8n-workflows` | n8n workflow backups and workflow-logic knowledge |
| | `insoftex-website` | Astro site insoftex.com (not in Mike's map of 2026-12-03) |

Example: campaign content in LinkedHelper (message texts, which campaigns exist) goes to `insoftex-linkedhelper`; changes to the
`lhremote` tool or the sync scripts stay here.
